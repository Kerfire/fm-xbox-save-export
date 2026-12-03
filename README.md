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
2. Download the latest `.zip` from [Releases](../../releases).
   Before extracting: right-click the `.zip` → **Properties** → tick **Unblock** → OK.
3. Extract it anywhere and double-click **`Export-FMXboxSave.bat`**.
4. Pick the save from the list (Enter = the most recent).
5. The file is written to `C:\Users\<you>\FM_Xbox_Exports\FM27 - <save name>.fm`.
   Exporting the same save again replaces that file.

You can read the whole script before running it: it is a single PowerShell file.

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
- After copying it checks that the size matches the Xbox index exactly and that the file is a
  FM save. If anything changed during the copy it retries; a failed export never replaces a
  previous good one.
- **Network**: one optional request to the GitHub API to check for a newer version.
  It never downloads or installs anything by itself. Disable with `-NoUpdateCheck`.

## If something goes wrong

| Message | What to do |
|---|---|
| *Football Manager is running* | Save, close FM completely and run it again. |
| *No Xbox / Game Pass version … was found* | Run it with the same Windows user that plays FM. Steam / Epic versions don't need this tool. |
| *Xbox is still syncing* / *Xbox is still writing this save* | Wait a minute after closing FM and try again. |
| *Could not read a save list* / *untested Xbox save format* | A game or Xbox app update may have changed the format. Please [open an issue](../../issues/new/choose). |
| Windows blocks the `.bat` (SmartScreen) | Delete the folder, unblock the `.zip` (step 2) and extract it again. |
| The window closes without a message | Open PowerShell in the folder and run `.\Export-FMXboxSave.ps1` to see the error. |

## Uninstall

Nothing is installed. Delete the extracted folder and, if you want, the `FM_Xbox_Exports` folder.

## Compatibility

| | Status |
|---|---|
| FM27 – Xbox app / PC Game Pass, Windows 11 | Tested |
| Older Game Pass versions (FM24, FM26…) | Detected automatically, **not tested** |
| Steam / Epic versions | Not needed: they already save `.fm` files |

## Not included (on purpose)

Writing a `.fm` back into the Xbox save system. It can corrupt saves, so it is out of scope.

## Disclaimer

Unofficial tool. Not affiliated with or endorsed by Sports Interactive, SEGA or Microsoft.
Keep backups of anything important. Provided as-is under the [MIT License](LICENSE).

---

## Español

Exporta partidas de **Football Manager** de la versión **Xbox / PC Game Pass** a un archivo `.fm` normal.

### Para qué sirve

La versión de Game Pass no guarda las partidas como `.fm`: cada partida se divide en trozos dentro
de una carpeta oculta de Xbox. Por eso las herramientas que piden un `.fm` (por ejemplo
**NG_Regens Manager**, para poner caras a los newgens) no las encuentran. Este script une los
trozos en un solo `.fm` y comprueba que la copia esté completa.

### Uso

1. En FM, **guarda la partida y cierra el juego**.
2. Descarga el `.zip` más reciente de [Releases](../../releases).
   Antes de descomprimir: clic derecho en el `.zip` → **Propiedades** → marca **Desbloquear** → Aceptar.
3. Descomprímelo donde quieras y haz doble clic en **`Export-FMXboxSave.bat`**.
4. Elige la partida de la lista (Enter = la más reciente).
5. El archivo queda en `C:\Users\<tu usuario>\FM_Xbox_Exports\FM27 - <nombre de la partida>.fm`.
   Si vuelves a exportar la misma partida, se reemplaza ese archivo.

Los mensajes salen en español si Windows está en español.

### Opciones (PowerShell)

```powershell
.\Export-FMXboxSave.ps1                     # lista las partidas y pregunta
.\Export-FMXboxSave.ps1 -Latest             # exporta la más reciente sin preguntar
.\Export-FMXboxSave.ps1 -OutputDir D:\FM    # elige la carpeta de salida
.\Export-FMXboxSave.ps1 -NoUpdateCheck      # no consulta GitHub
```

### Seguridad

- **Solo lectura**: no modifica el juego ni tus partidas de Xbox; solo crea el `.fm` de salida.
- No se ejecuta con FM abierto y espera a que Xbox termine de sincronizar.
- Verifica que el tamaño coincida exactamente con el índice de Xbox y que el archivo sea una partida
  de FM. Si algo cambia durante la copia, reintenta; una exportación fallida nunca reemplaza a una buena.
- **Red**: una sola consulta opcional a GitHub para avisarte si hay versión nueva. Nunca descarga
  ni instala nada por sí sola. Se desactiva con `-NoUpdateCheck`.

### Si algo falla

| Mensaje | Qué hacer |
|---|---|
| *Football Manager está abierto* | Guarda, cierra FM del todo y vuelve a ejecutarlo. |
| *No encontré partidas de la versión Xbox / Game Pass* | Ejecútalo con el mismo usuario de Windows con el que juegas. Las versiones de Steam / Epic no lo necesitan. |
| *Xbox está sincronizando* / *Xbox todavía está escribiendo esta partida* | Espera un minuto después de cerrar FM y reintenta. |
| *No se pudo leer una lista de partidas* / *formato de Xbox no probado* | Una actualización del juego o de Xbox pudo cambiar el formato. [Abre un reporte](../../issues/new/choose). |
| Windows bloquea el `.bat` (SmartScreen) | Borra la carpeta, desbloquea el `.zip` (paso 2) y descomprímelo de nuevo. |
| La ventana se cierra sin mensaje | Abre PowerShell en la carpeta y ejecuta `.\Export-FMXboxSave.ps1` para ver el error. |

### Desinstalar

No se instala nada. Borra la carpeta descomprimida y, si quieres, la carpeta `FM_Xbox_Exports`.

### Compatibilidad

| | Estado |
|---|---|
| FM27 – app Xbox / PC Game Pass, Windows 11 | Probado |
| Versiones anteriores de Game Pass (FM24, FM26…) | Se detectan solas, **sin probar** |
| Versiones de Steam / Epic | No hace falta: ya guardan archivos `.fm` |

No incluye (a propósito) devolver un `.fm` a Xbox: podría dañar partidas.

Herramienta no oficial, sin relación con Sports Interactive, SEGA ni Microsoft. Licencia [MIT](LICENSE).
