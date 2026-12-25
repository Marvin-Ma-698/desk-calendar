# 装好的 app 叫什么，脚本用哪种语言说话。已经装过的，名字不变
# The name of the installed app and the language of these scripts. An installed copy keeps its name.
[[ "$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p)" == *zh* ]] && zh=1 || zh=
say() { [[ -n $zh ]] && echo "$1" || echo "$2" }
if [[ -d "/Applications/桌面日程.app" ]]; then name="桌面日程"; elif [[ -d "/Applications/Desk Calendar.app" ]]; then name="Desk Calendar"; elif [[ -n $zh ]]; then name="桌面日程"; else name="Desk Calendar"; fi
