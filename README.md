# Fix Trailing Space

Fixes a Windows folder whose name ends with one or more spaces. Drag the folder onto the tool. The tool renames the folder in the same location. It does not delete the folder or its contents.

## Use

1. Keep `Fix-Trailing-Space.cmd` and `Fix-Trailing-Space.ps1` in the same folder.
2. Drag the folder onto `Fix-Trailing-Space.cmd`.
   Or double-click `Fix-Trailing-Space.cmd`, drag the folder into the window, and press Enter.
3. Read the result. Press any key to close the window.

You can drop several folders at once. If you cannot drag the folder, type or paste its full path into the window and press Enter. Leave the line empty to quit.

Example result:

```
[FIXED] [Project ] -> [Project]
        Location: D:\Work
```

## What it does

- Reads the real folder name through the `\\?\` extended path, which keeps trailing spaces intact.
- Removes trailing spaces from the folder name only.
- Renames the folder in its current parent folder. File and folder contents are not touched.
- Checks the new name first. If a file or folder with that name already exists, it stops and changes nothing.
- If Windows removes trailing spaces from the dropped path, the tool looks in the parent folder for one matching folder with trailing spaces. If more than one folder matches, it stops and changes nothing.

## Limits

- Folders only. Files are not renamed.
- Only the dropped folder is renamed. Subfolders are not changed.
- Trailing dots are not changed.
- Windows can block the rename if a program uses the folder or you lack permission. Close programs that use the folder, then try again.
- The parent folder must accept extended paths. A network folder can fail if the server does not accept extended UNC paths.
- Requires Windows PowerShell 5.1 or later, which is included with Windows 10 and Windows 11.
- The launcher uses `-ExecutionPolicy Bypass` for that PowerShell process only. It does not change system settings.
- Administrator rights are not usually necessary. Use an account that can rename the folder.

## Test

Run the automated tests:

```
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Tests\Test-FixTrailingSpace.ps1
```

The tests use a temporary scratch folder and remove it at the end.

## Files

- `Fix-Trailing-Space.cmd`: drag-and-drop launcher.
- `Fix-Trailing-Space.ps1`: fixer logic.
- `Tests\Test-FixTrailingSpace.ps1`: automated tests.
