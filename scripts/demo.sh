#!/bin/bash
# Demo copy of the whole app with four made-up accounts, to look at anything about accounts without
# touching a real login. Own bundle id, own home folder, mock figures, no network.
#   scripts/demo.sh        build and open it, settings changed in it last time are kept
#   scripts/demo.sh --one  one account per provider instead of two
#   scripts/demo.sh --welcome  the first launch: no account yet, the welcome window finds two logins
#   scripts/demo.sh --shots DIR  pictures of the panel, the pages of the settings and the welcome window, drawn off
#                            screen in light and dark, then it closes. SHOT_DEFAULTS="-language de" adds settings.
#   scripts/demo.sh --stop close it
set -uo pipefail
cd "$(dirname "$0")/.."

ID=in.pooya.tokenwatch.demo
DD="$HOME/Library/Developer/Xcode/DerivedData/TokenWatch-demo"
APP="$DD/TokenWatchDemo.app"
BIN="$APP/Contents/MacOS/TokenWatch"
FAKE_HOME="$DD/home"
SIGN=$(scripts/signing.sh)
mkdir -p "$DD" "$FAKE_HOME/Library/Preferences"

stop() { pkill -f "$BIN"; while pgrep -f "$BIN" >/dev/null; do sleep 0.1; done; }
[ "${1:-}" = "--stop" ] && { stop; exit 0; }

if ! xcodebuild -project TokenWatch.xcodeproj -scheme TokenWatch -configuration Debug \
    -derivedDataPath "$DD" -skipPackageUpdates build CODE_SIGN_IDENTITY="$SIGN" \
    CODE_SIGN_STYLE=Manual PROVISIONING_PROFILE_SPECIFIER="" DEVELOPMENT_TEAM="" >"$DD/demo-build.log" 2>&1; then
  grep -E "error:" "$DD/demo-build.log" | sort -u
  exit 1
fi

stop
rm -rf "$APP"
cp -R "$DD/Build/Products/Debug/TokenWatch.app" "$APP"
# The widgets read the real app's file and carry its id, so the demo goes without them
rm -rf "$APP/Contents/PlugIns"
pluginkit -r "$DD/Build/Products/Debug/TokenWatch.app/Contents/PlugIns/TokenWatchWidget.appex" 2>/dev/null
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $ID" -c "Set :CFBundleDisplayName TokenWatch Demo" "$APP/Contents/Info.plist"
codesign --force --sign "$SIGN" --preserve-metadata=entitlements "$APP" 2>/dev/null || exit 1

defaults export $ID "$DD/seed.plist" 2>/dev/null || rm -f "$DD/seed.plist"
python3 - "$DD/seed.plist" "${1:-}" <<'P' || exit 1
import json, plistlib, sys, uuid
path, one, welcome = sys.argv[1], sys.argv[2] == "--one", sys.argv[2] == "--welcome"
try: saved = plistlib.load(open(path, "rb"))
except Exception: saved = {}

def account(number, name, org, provider, key):
    return {"id": str(uuid.UUID(int=number)).upper(), "sessionKey": key, "organizationId": org, "organizationName": name,
            "createdAt": 0, "provider": provider, "credentialSource": "manual"}
def plan(tier, rate="", name="", team=None):
    return {"tier": tier, "rateLimitTier": rate, "displayName": name} | ({"team": team} if team else {})

claude = [account(1, "work@example.com", "demo-org", "claude", "sk-ant-ort01-fake-1"),
          account(2, "home@example.com", "demo-org-2", "claude", "sk-ant-ort01-fake-2")]
codex = [account(3, "work@example.com", "demo-codex", "codex", "rt.fake-1"),
         account(4, "home@example.com", "demo-codex-2", "codex", "rt.fake-2")]
plans = [plan("claude_team", "default_claude_max_5x", team="Acme"), plan("max", "default_claude_max_20x"),
         plan("self_serve_business", name="Business Premium", team="Acme"), plan("plus")]

# What the demo opens with the first time. Anything changed in it afterwards wins.
first = {"displayMode": "custom", "AppleLanguages": ["en"],
         "customDisplayTypes": ["five_hour", "seven_day", "codex_primary", "codex_secondary"],
         "tools.tracked": ["cursor", "gemini", "copilot"]}
# Written every time. The two userLoggedOut flags stop it adopting the logins of this Mac.
fixed = {"debugModeEnabled": True, "cliSync.userLoggedOut": True, "codexCLI.userLoggedOut": True,
         "multiAccountMigrated": True, "isFirstLaunch": False,
         "hasLaunched": True, "notificationsEnabled": False, "SUEnableAutomaticChecks": False, "SUHasLaunchedBefore": True,
         "DEBUG_accounts": json.dumps(claude[:1] if one else claude), "DEBUG_accounts_codex": json.dumps(codex[:1] if one else codex),
         "DEBUG_currentAccountId": claude[0]["id"], "DEBUG_currentCodexAccountId": codex[0]["id"],
         "DEBUG_tool_logins": json.dumps([] if one else [{"id": str(uuid.UUID(int=5)).upper(), "tool": "cursor", "token": "fake", "name": "home@example.com"}]),
         "account.plans": json.dumps({a["id"]: p for a, p in zip(claude + codex, plans)}).encode()}
if welcome:
    fixed |= {"hasLaunched": False, "isFirstLaunch": True, "DEBUG_accounts": "[]", "DEBUG_accounts_codex": "[]", "DEBUG_tool_logins": "[]", "tools.tracked": []}
    for key in ("DEBUG_currentAccountId", "DEBUG_currentCodexAccountId"):
        fixed.pop(key)
        saved.pop(key, None)
plistlib.dump(first | saved | fixed, open(path, "wb"))
P
defaults import $ID "$DD/seed.plist" || exit 1

# A made-up Codex login file in the demo's own home, so "Codex" under Add Account can be tried too
mkdir -p "$FAKE_HOME/.codex"
python3 - "$FAKE_HOME/.codex/auth.json" <<'P'
import base64, json, sys
jwt = lambda claims: "h." + base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=") + ".s"
json.dump({"tokens": {"access_token": jwt({"exp": 4102444800}), "id_token": jwt({"email": "codex@example.com"}),
                      "account_id": "demo-workspace"}}, open(sys.argv[1], "w"))
P

# Made-up percentages of the last 90 days for the Claude Limits card, in the demo's own home
python3 - "$FAKE_HOME/Library/Application Support/in.pooya.tokenwatch" <<'P'
import datetime, json, os, random, sys, uuid
random.seed(7)
now = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
usage = []
for number, account in enumerate(("demo-org/work@example.com", "demo-org-2/home@example.com")):
    session = week = 0.0
    for step in range(90 * 48, -1, -1):
        time = now - datetime.timedelta(minutes=30 * step)
        if step % 10 == 0: session = 0
        if step % 336 == 100: week = 0
        if 8 <= time.astimezone().hour < 23 and time.toordinal() * (number + 3) % 7:
            more = random.random() * (14 - 5 * number)
            session, week = min(100, session + more), min(100, week + more / 11)
        usage.append({"id": str(uuid.uuid4()).upper(), "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ"), "account": account,
                      "sessionPercentage": round(session), "weeklyPercentage": round(week), "modelPercentages": {"Opus": round(week * .6)}})
os.makedirs(sys.argv[1], exist_ok=True)
json.dump({"usage": sorted(usage, key=lambda one: one["timestamp"]), "billing": []}, open(sys.argv[1] + "/usageHistory.json", "w"))
P

if [ "${1:-}" = "--shots" ]; then
  mkdir -p "$2"
  CFFIXED_USER_HOME="$FAKE_HOME" TOKENWATCH_SHOTS="$(cd "$2" && pwd)" "$BIN" ${SHOT_DEFAULTS:-} >/dev/null 2>&1
  ls "$2"
  exit
fi

CFFIXED_USER_HOME="$FAKE_HOME" nohup "$BIN" >/dev/null 2>&1 &
disown
[ "${1:-}" = "--welcome" ] && echo "Demo open: the welcome window" || echo "Demo open: click the coloured numbers in the menu bar"
