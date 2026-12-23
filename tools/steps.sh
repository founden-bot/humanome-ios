#!/bin/bash
# What the next build does, by LANE: phone and phone2 share the iPhone's tests (phone2 buys Pro too, as buy does), pad
# runs the iPad's. phoneshots and padshots take the store's pictures in English, wordshots and padwordshots in every
# other language. words goes through the app in every language and takes those pictures too; words-De-Es-Pt does it in
# those languages alone, so two Macs share the work (words-De-Es-Pt words-Fr-It-Nl). A file tools/languages (De Es Pt)
# pushed while such a Mac is here has it do those next; take the file away after. buy buys Pro on an older iOS
# (test purchases never end on the iOS 26.5 simulator: developer.apple.com/forums/thread/826971). ship archives the app
# for the App Store. OUT is the folder that comes back.
OUT="$1"; DD=/tmp/dd; PHONE="iPhone 17 Pro Max"; PAD="iPad Pro 13-inch (M5)"; LANE="${LANE:-phone}"
xcodegen generate --quiet || exit 1
errors() { grep -E "error:|warning: (variable|immutable|initialization|unused)" "$1" | sed "s#$PWD/##" | sort -u | head -80; }
archive() {
  rm -rf /tmp/a.xcarchive /tmp/p; mkdir -p /tmp/p/Payload
  xcodebuild archive -project Humanome.xcodeproj -scheme Humanome -configuration Release -destination 'generic/platform=iOS' -derivedDataPath $DD \
    -archivePath /tmp/a.xcarchive CURRENT_PROJECT_VERSION="$(date -u +%y%m%d%H%M)" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO > /tmp/archive.log 2>&1 \
    || { errors /tmp/archive.log > "$OUT/errors.txt"; tail -60 /tmp/archive.log > "$OUT/build-tail.log"; return 1; }
  cp -R /tmp/a.xcarchive/Products/Applications/Humanome.app /tmp/p/Payload/
  (cd /tmp/p && zip -qry "$OUT/Humanome.ipa" Payload)
  plutil -p /tmp/p/Payload/Humanome.app/Info.plist > "$OUT/info.txt"
  (cd /tmp/p/Payload/Humanome.app && find . -type f | xargs ls -la | awk '{print $5, $9}') > "$OUT/files.txt"
  grep "warning:" /tmp/archive.log | sed "s#$PWD/##" | sort -u | head -40 > "$OUT/warnings.txt"
  ls -la "$OUT"; echo "archived after $SECONDS s"
}
case "$LANE" in ship*) archive; exit $?;; esac
# A machine that is at work here already makes the store build too: Macs are often short.
case "$LANE" in padshots|words|words-*|padwordshots) archive; echo "store build: exit $? after $SECONDS s"; sh /tmp/send.sh part;; esac
D="$PHONE"; case "$LANE" in pad*) D="$PAD";; esac; DEST="platform=iOS Simulator,name=$D"
if [ "$LANE" = buy ] || [ "$LANE" = phone2 ]; then
  xcrun simctl list runtimes | grep iOS
  # The oldest iOS here that the app runs on, with an iPhone it knows.
  RT=$(xcrun simctl list runtimes -j | python3 -c "
import json,sys
r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']]
r.sort(key=lambda x:[int(n) for n in x['version'].split('.')]); r=[x for x in r if [int(n) for n in x['version'].split('.')]>=[17,4]]
t=([d for d in r[0]['supportedDeviceTypes'] if d['name']=='iPhone 17 Pro Max'] or [d for d in r[0]['supportedDeviceTypes'] if d['name'].startswith('iPhone 1')])[-1]; print(r[0]['identifier'],t['identifier'],r[0]['version'],t['name'].replace(' ','_'))")
  set -- $RT; echo "buying on $4, iOS $3"; xcrun simctl delete Buyer 2>/dev/null
  # By id: a destination by name alone means the newest iOS.
  D=$(xcrun simctl create Buyer "$2" "$1"); DEST="platform=iOS Simulator,id=$D"
fi
(xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" -b; xcrun simctl status_bar "$D" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3) > /dev/null 2>&1 &
xcodebuild build-for-testing -project Humanome.xcodeproj -scheme Humanome -destination "$DEST" -derivedDataPath $DD \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- > /tmp/build.log 2>&1 || { errors /tmp/build.log > "$OUT/errors.txt"; tail -60 /tmp/build.log > "$OUT/build-tail.log"; exit 1; }
wait
echo "built in $SECONDS s"; sh /tmp/send.sh part
# A fresh install, or the two free questions of an earlier round are already used.
xcrun simctl uninstall "$D" co.humanome.app 2>/dev/null
run() { # name tests...
  n=$1; shift; a=""; for t in "$@"; do case "$t" in -*) a="$a -skip-testing:${t#-}";; *) a="$a -only-testing:$t";; esac; done
  rm -rf /tmp/$n.xcresult
  xcodebuild test-without-building -project Humanome.xcodeproj -scheme Humanome -destination "$DEST" -derivedDataPath $DD $a \
    -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 240 -resultBundlePath /tmp/$n.xcresult > /tmp/$n.log 2>&1
  echo "$n exit $? after $SECONDS s"
  grep -E "error:|Test Case.*(passed|failed)|Fatal|crash" /tmp/$n.log | sed "s#$PWD/##" | sort -u | head -80
  mkdir -p "$OUT/$n" && xcrun xcresulttool export attachments --path /tmp/$n.xcresult --output-path "$OUT/$n" > /dev/null 2>&1
  sh /tmp/send.sh part
}
# A fresh install for each language: one phone gets two free questions a day.
pictures() { xcrun simctl uninstall "$D" co.humanome.app 2>/dev/null; run store-$1 HumanomeUITests/StoreInLanguagesTests/test$1; }
T=HumanomeUITests/ScreensTests
case "$LANE" in
  phone) run store HumanomeUITests/StoreTests; run ask $T/testOnAsk HumanomeTests/HumanomeTests/testTheExternalGenitalsAreDrawnOnlyWhenAskedFor; run body $T/test1BodySearchAndPart $T/test3Quiz;;
  words|words-*) L="De Es Pt Fr It Nl"; [ "$LANE" = words ] || L=$(echo "${LANE#words-}" | tr - ' '); [ -s tools/languages ] && L=$(cat tools/languages)
    run unit HumanomeTests/HumanomeTests/testEveryLanguageIsWhole; for l in $L; do pictures $l; done; for l in $L; do run $l HumanomeUITests/LanguageTests/test$l; done;;
  phoneshots) run store HumanomeUITests/StoreTests;;
  wordshots|padwordshots) for l in De Es Pt Fr It Nl; do pictures $l; done;;
  padshots) run find HumanomeUITests/StoreTests/test5FindIt; run store HumanomeUITests/StoreTests -HumanomeUITests/StoreTests/test5FindIt;;
  phone2) run pro $T/test7ProAndYou; run buying HumanomeTests/HumanomeTests/testBuyingProOpensIt; run sheet $T/test9ProOnTheSheet; run tutor $T/test2Tutor; run find $T/test4FindIt; run library $T/test8Library; run unit HumanomeTests -HumanomeTests/HumanomeTests/testBuyingProOpensIt;;
  buy) run pro $T/test7ProAndYou; run buying HumanomeTests/HumanomeTests/testBuyingProOpensIt; run sheet $T/test9ProOnTheSheet; run old $T/test1BodySearchAndPart $T/test8Library;;
  pad) run store HumanomeUITests/StoreTests; for t in test1BodySearchAndPart test3Quiz test2Tutor test4FindIt test5Muscles test6NervesDark test8Library; do run $t $T/$t; done;;
esac
