#!/bin/zsh
# 编译，放进“应用程序”，并设为登录后自动显示。会先退出正在运行的“桌面日程”。
# 新版启动不了的话，自动换回上一版。
# Builds the app, puts it into Applications and shows it after every login. Quits the running copy first.
# If the new version does not start, the previous one comes back.
set -euo pipefail
cd "${0:A:h}/.."
./scripts/build.sh
source scripts/name.sh
label=local.deskcalendar.app dest="/Applications/$name.app" plist=~/Library/LaunchAgents/local.deskcalendar.app.plist
last=~/"Library/Application Support/DeskCalendar/previous.zip"

stop() {
  launchctl bootout "gui/$UID/$label" 2>/dev/null || true # 由系统启动的那份
  pkill -x DeskCalendar || true                            # 手动打开的那份
  for i in {1..50}; do                                     # 最多等 5 秒，等它们完全退出
    pgrep -x DeskCalendar >/dev/null || launchctl print "gui/$UID/$label" >/dev/null 2>&1 || break
    sleep 0.1
  done
}
start() { # 6 秒后还在运行、中途没有重启过，才算启动成功
  "$dest/Contents/MacOS/DeskCalendar" --autostart || return 1
  launchctl bootstrap "gui/$UID" "$plist" || return 1
  sleep 6
  local s="$(launchctl print "gui/$UID/$label" 2>/dev/null)"$'\n'
  [[ $s == *"state = running"* && $s == *"runs = 1"$'\n'* ]]
}

stop
if [[ -d "$dest" ]]; then mkdir -p "${last:h}"; ditto -c -k --keepParent "$dest" "$last"; fi
rm -rf "$dest"
mv "dist/$name.app" "$dest"
if start; then say "已安装并启动：$dest" "Installed and running: $dest"; exit 0; fi

say "新版启动后没有正常运行，崩溃记录在“控制台”的“崩溃报告”里。" "The new version did not keep running. See Crash Reports in the Console app."
[[ -f "$last" ]] || exit 1
stop
rm -rf "$dest"
ditto -x -k "$last" "${dest:h}"
if start; then say "已换回上一版。" "The previous version is back."; else say "上一版也没能启动。" "The previous version did not start either."; fi
exit 1
