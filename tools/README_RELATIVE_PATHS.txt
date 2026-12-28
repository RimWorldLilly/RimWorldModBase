Relative-path versions of the uploaded RimWorldModBase\tools scripts.

Install: copy these files over the same-named files in
  Mods\RimWorldModBase\tools
Then commit and push RimWorldModBase. If you run pull_all_mods_force.bat
before pushing, force pull resets RimWorldModBase to upstream and these
local changes are discarded again.

Rules used everywhere:
  script in Mods                     -> Mods root is .
  script in Mods\RimWorldModBase     -> Mods root is ..
  script in Mods\RimWorldModBase\tools -> Mods root is ..\..
No drive-letter paths are hardcoded. steamcmd is found from the
STEAMCMD environment variable, PATH, or steamcmd.exe /
steamcmd\steamcmd.exe in an ancestor folder of the script.
fix_mods_permissions.bat defaults to the drive the script is on;
a relative target argument is resolved from the script folder.

Not included: logs, reports, and pull_all_mods_force.bat.bak
(the .bak is the old version; do not run it).
