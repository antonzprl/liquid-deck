// What Claude Code tells him: it starts this script with every step, so it has to be quick: only bash itself, no other programs but head and cat.
// It says what kind of step it is, never which command, file, tool of yours or message. The app writes it into Claude Code's settings (api.claude.hook).
const PORT = 47811;
// The third is the version of Claude Code that brought it, if that was not long ago: up to 2.1.100 a name it did not know made it ignore the whole settings.json
const events = [["SessionStart", "hello"], ["UserPromptSubmit", "prompt"], ["PreToolUse", "tool"], ["PostToolUse", "done"], ["PostToolUseFailure", "broke", "2.1.119"], ["PermissionRequest", "asks", "2.0.45"], ["Notification", "note"],
  ["SubagentStart", "agent", "2.0.43"], ["SubagentStop", "agentend"], ["PreCompact", "squeeze"], ["Stop", "stop"], ["StopFailure", "fail", "2.1.78"], ["Interrupt", "stopped", "2.1.335"], ["SessionEnd", "end"]];
const text = `#!/bin/bash
# Liquid Deck: tells the Axolotl what kind of work Claude Code does. Switch it off in Liquid Deck under Connections.
export LC_ALL=C
input=$(/usr/bin/head -c 6000; /bin/cat >/dev/null)
get() { k="\\"$1\\":\\""; v=; case $input in *"$k"*) v=\${input#*"$k"}; v=\${v%%'"'*};; esac; }
get session_id; id=$v; get agent_id; agent=$v; ev=$1 kind=
case $ev in
tool|asks|done|broke) get tool_name
  case $v in
  Bash) get command; case " $v " in
    *"git push"*|*"gh release"*|*"npm publish"*|*deploy*) kind=push;;
    *"git commit"*|*"git merge"*|*"git rebase"*) kind=commit;;
    *" install "*|*"npm ci"*|*"npm i "*|*"npm add "*|*"yarn add "*) kind=install;;
    *[[:space:]/_.-]test*|*pytest*|*jest*|*playwright*|*[[:space:]/]lint*) kind=testing;;
    *[[:space:]/_.-]build*|*" make "*|*swiftc*|*" cargo "*|*" tsc "*|*esbuild*) kind=build;;
    *" curl "*|*" wget "*) kind=web;;
    *" ssh "*|*" scp "*|*" rsync "*) kind=remote;;
    *" docker "*|*" serve "*|*"run dev"*|*"run start"*|*"npm start"*|*http.server*) kind=server;;
    *" grep "*|*" rg "*|*" find "*) kind=searching;;
    *"git log"*|*"git diff"*|*"git status"*|*"git show"*|*"git branch"*|*"git checkout"*|*"git switch"*) kind=branches;;
    *" python "*|*" python3 "*|*" pip "*) kind=python;;
    *" rm "*|*" trash "*|*"git clean"*) kind=cleanup;;
    *" sleep "*) kind=waiting;;
    *) kind=command;; esac;;
  Edit|Write|MultiEdit|NotebookEdit) kind=writing;;
  Read) kind=reading;;
  Grep|Glob|LS|ToolSearch) kind=searching;;
  WebSearch|WebFetch) kind=web;;
  Task|Agent|Workflow) kind=agents;;
  Todo*|TaskCreate|TaskUpdate|EnterPlanMode|*update_plan) kind=plan;;
  Skill) kind=skill;;
  AskUserQuestion|ExitPlanMode) kind=asks;;
  mcp__*[Bb]rowser*|mcp__*[Cc]hrome*|mcp__*playwright*) kind=browser;;
  Monitor|ScheduleWakeup|TaskOutput) kind=waiting;;
  mcp__*) kind=plug;;
  *) kind=command;; esac;;
hello) get source; [ "$v" = compact ] && kind=compact;;
note) get notification_type; case $v in permission_prompt|elicitation_dialog|agent_needs_input) ev=asks kind=note;; *) exit 0;; esac;;
fail) get error; case $v in *limit*|*billing*) kind=limit;; esac;;
esac
printf 'axolotl\t%s\t%s\t%s\t%s\t%s' "$ev" "\${id:0:40}" "$kind" "$__CFBundleIdentifier" "\${agent:0:40}" 2>/dev/null >/dev/udp/127.0.0.1/${PORT}
exit 0
`;
/// those this version knows. Without a version only the old ones
const known = (version) => events.filter((e) => !e[2] || (version && e[2].localeCompare(version, "en", { numeric: true }) <= 0));
module.exports = { events, known, text, PORT };
