# FM Xbox Save Export

Export **Football Manager** saves from the **Xbox app / PC Game Pass** version to a normal `.fm` file.

*[Leer en español](#español)*

## Why

The Game Pass version of Football Manager does not keep saves as `.fm` files. Each save is split
into numbered blobs inside a hidden Xbox folder, so tools that ask for a `.fm` file (for example
**NG_Regens Manager**, used to give faces to newgens) can't find them.

This script joins those blobs back into a single `.fm` file and checks that the copy is complete.

## Use

1. In Football Manager, **save your game and close FM**.
2. Download the latest `.zip` from [Releases](../../releases), extract it anywhere.
3. Double-click **`Export-FMXboxSave.bat`**.
4. Pick the save from the list (Enter = the most recent).
5. The file is written to `C:\Users\<you>\FM_Xbox_Exports\<save name>.fm`.
   Exporting the same save again overwrites that file.

If Windows shows a "SmartScreen" / "downloaded from the internet" warning: right-click the `.zip`
→ **Properties** → tick **Unblock** → OK, *before* extracting. You can read the whole script first —
it is a single PowerShell file of about 200 lines.

### Options (PowerShell)

```powershell
.\Export-FMXboxSave.ps1                     # list saves and ask
.\Export-FMXboxSave.ps1 -Latest             # export the most recent save without asking
.\Export-FMXboxSave.ps1 -OutputDir D:\FM    # choose the output folder
.\Export-FMXboxSave.ps1 -NoUpdateCheck      # don't contact GitHub
```

## Safety

- **Read-only**: it never writes to the game folder or to your Xbox saves. It only creates the
  output `.fm` file.
- It refuses to run while FM is open and waits until Xbox has finished syncing the saves.
- After copying it verifies the size against the Xbox index and the `.fm` header. If anything
  changed during the copy it retries; a failed export never replaces a previous good one.
- **Network**: only one optional request to the GitHub API to check for a newer version.
  It never downloads or installs anything by itself. Disable with `-NoUpdateCheck`.

## Compatibility

| | Status |
|---|---|
| FM27 – Xbox app / PC Game Pass, Windows 11 | Tested |
| Older Game Pass versions (FM24, FM26…) | Detected automatically, **not tested** |
| Steam / Epic versions | Not needed: they already save `.fm` files |

The Xbox save format is not documented. A future game or Xbox app update could change it —
if the export fails, please [open an issue](../../issues/new/choose).

## Not included (on purpose)

Writing a `.fm` back into the Xbox save system. It can corrupt saves, so it is out of scope.

## Disclaimer

Unofficial tool. Not affiliated with or endorsed by Sports Interactive, SEGA or Microsoft.
Keep backups of anything important. Provided as-is under the [MIT License](LICENSE).

---

## Español

Exporta partidas de **Football Manager** de la versión **Xbox / PC Game Pass** a un archivo `.fm` normal,
para usarlas en herramientas como **NG_Regens Manager**.

1. En FM, **guarda la partida y cierra el juego**.
2. Descarga el `.zip` más reciente de [Releases](../../releases) y descomprímelo.
   Si Windows avisa que viene de internet: clic derecho en el `.zip` → **Propiedades** → **Desbloquear**.
3. Doble clic en **`Export-FMXboxSave.bat`** y elige la partida (Enter = la más reciente).
4. El archivo queda en `C:\Users\<tu usuario>\FM_Xbox_Exports\<nombre de la partida>.fm`.

Solo **lee** tus partidas de Xbox: no modifica el juego ni tus partidas. La única conexión es una
consulta opcional a GitHub para avisarte si hay versión nueva (nunca descarga nada sola).
Los mensajes salen en español si Windows está en español.

Herramienta no oficial, sin relación con Sports Interactive, SEGA ni Microsoft.
