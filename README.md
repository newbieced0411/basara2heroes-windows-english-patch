# Basara 2 Heroes: Windows Gameplay Localization

Unofficial, source-only local patch recipe for the Japanese Wii RBSJ08 game
and the Windows build of PotatoRecomp/B2HWii-Android. Not affiliated with
Capcom. Follow upstream build instructions and the upstream GPLv3 terms
when sharing changes to its source. See the upstream project:
https://github.com/PotatoRecomp/B2HWii-Android

No game, disc image, executable, recompiled game code, saves, original
graphics, prepared texture packs, or patched archives are distributed here.
You need your own legally acquired Japanese Wii RBSJ08 disc dump.

1. Build the native Windows port using upstream's [Windows build directions](https://github.com/PotatoRecomp/B2HWii-Android#building).
2. In that checkout, put your locally extracted disc at assets\basara-heroes.
   Copy Build-GameplayMessagesEnglish.ps1 and GameplayMessagesEnglish.json
   to a local subfolder of that checkout (for example, local).
3. On Windows with PowerShell 7.4 or newer, run Build-GameplayMessagesEnglish.ps1 -Destination
   followed by a new folder path. This creates a local overlay from your
   own archive, leaving the input files untouched.
4. In that build's UserData\Config.toml, use the existing [paths] section
   and add overlay_roots = ["C:/path/to/your/local/overlay"].
   The folder named there must contain the generated linkData.afs.
5. Restart the Windows build. Remove only that overlay_roots entry to revert.

Current coverage: startup, Save and Load prompts, Options and controller
text, Free Battle navigation, battle-prep text, and equipment actions.
This is not a full translation. Stage and character names, battle-condition
badges, voices, and story dialogue are intentionally unchanged. In-battle
pause, mission text, and some other screens are not fully tested. This
repository patches native text only; it does not include UI artwork or
modified texture assets. Do not upload generated archives or your game
workspace.
