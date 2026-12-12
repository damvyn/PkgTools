# 🛠️ PkgTools

PkgTools is a PowerShell module for application packaging and Windows desktop administration.
It collects the commands used day to day when preparing apps for VDI / golden images and
managed desktops:

- turn `.reg` files, shortcuts and RES ONE exports into PowerShell scripts or GPO XML,
- inspect MSI packages, installed products, file associations, shortcuts and special folders,
- download Microsoft Store apps for offline installation,
- manage shortcut permissions and AD application groups in bulk,
- pretty-print JSON, XML, HTML and YAML,
- small helpers: zip/unzip, DNS lookup, file-lock check, folder tree.

Works in Windows PowerShell 5.1 and PowerShell 7+. Most commands are Windows-only
(registry, COM, MSI); `Import-AppGroup` needs the ActiveDirectory module (RSAT).

## Installation

Clone the repository and import the module by path:

```powershell
git clone https://github.com/damvyn/PkgTools.git C:\Tools\PkgTools
Import-Module C:\Tools\PkgTools\PkgTools.psd1
```

`Import-Module PkgTools` (by name) works only when the module is in a folder listed in
`$env:PSModulePath`, in a subfolder named `PkgTools`. To set that up, clone into your user modules
folder. Build the path with `GetFolderPath`, because Documents may be redirected (for example to OneDrive):

```powershell
$modules = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Modules'
# Windows PowerShell 5.1: 'WindowsPowerShell\Modules' instead of 'PowerShell\Modules'
git clone https://github.com/damvyn/PkgTools.git (Join-Path $modules 'PkgTools')
Import-Module PkgTools
```

Get full help for any command with `Get-Help <Command> -Full`.

## Examples

**1. Turn a registry export into a PowerShell install script**

```powershell
reg export "HKLM\SOFTWARE\Contoso\App" .\app.reg
Convert-RegToScript -FilePath .\app.reg
# The generated code is copied to the clipboard and opened in Notepad.
```

**2. Check what an MSI and a transform will do before packaging**

```powershell
Get-MSIProperty -FilePath .\App.msi -Transform .\Custom.mst |
    Select-Object ProductName, ProductCode, ProductVersion, ALLUSERS

Get-MSIProperty -FilePath .\App.msi -SummaryInfo     # Title, Author, RevisionNumber (= PackageCode), ...
Get-Arp -Name '*Contoso*'                            # is it installed already, and how to uninstall it
```

**3. Read API responses and config files**

```powershell
# Minified JSON from a web API, shown page by page
(Invoke-WebRequest https://api.github.com/repos/PowerShell/PowerShell).Content | formatted

# Re-indent a YAML pipeline to 4 spaces and save it (comments are kept)
(Format-StructuredText -Path .\azure-pipelines.yml -IndentSize 4) | Set-Content .\azure-pipelines.yml
```

## Commands

### Conversion to scripts

| Command | Description |
|---|---|
| **Convert-RegToScript** | Converts a `.reg` file to native PowerShell (`New-Item` / `New-ItemProperty`), including key and value deletions. The result is copied to the clipboard and opened in Notepad. `-FilePath` |
| **Convert-RegToGpoXml** | Converts a `.reg` file to Group Policy Preferences registry XML, ready to paste into a GPO. `-regPath`, `-xmlPath` |
| **Convert-RegEscapeCodes** | Removes `.reg` escaping from a string (`\\` → `\`, `\"` → `"`). |
| **Convert-ResToScript** | Converts a RES ONE Workspace XML export to one script per application: start command, registry, environment variables, scripts and linked actions. Returns an object per app unless `-Silent`. `-Path` (pipeline), `-OutputDir`, `-Force` |
| **Convert-ShortcutToScript** | Turns application shortcuts into PowerShell launcher scripts plus new shortcuts that call them, keeping the folder structure. `-Source` (pipeline), `-target`, `-scripts`, `-prefix`, `-sourceBase`, `-template` |

### Packages and installed software

| Command | Description |
|---|---|
| **Get-MSIProperty** | Returns the MSI Property table as one object (a property per MSI property), optionally with transforms applied in order, or the Summary Information stream. `-FilePath`, `-Transform`, `-SummaryInfo` |
| **Get-Arp** | Lists installed products as shown in Programs and Features (64-bit, 32-bit and per-user uninstall keys): Vendor, Name, Version, InstallDate, Uninstall. `-Name`, `-Vendor` (wildcards) |
| **Get-StorePackage** | Downloads a Microsoft Store app and its dependencies into one folder with an `Install.ps1`, without the Store app or an account. Falls back to the Win32 installer for EXE/MSI Store apps. `-ProductId`, `-OutputPath`, `-Architecture`, `-Ring`, `-Market`, `-ListOnly` |
| **Get-Assoc** | Lists file associations: extension, ProgId description, open command and the target app's description. `-ProgramPath` (wildcard on the command) |

### Shortcuts and permissions

| Command | Description |
|---|---|
| **Get-Shortcut** | Reads `.lnk` files (Start Menu for all users and the current user by default): name, path, target, arguments, working folder. `-Path`, `-Filter` |
| **Update-ShortcutTarget** | Finds and replaces text in the target and comment of shortcuts. `-oldString`, `-newString`, `-FilePath` (pipeline) |
| **Set-ShortcutAccess** | Grants AD groups read access to shortcuts from a CSV (`ADDescription,ADName`) and disables inheritance. `-dump` writes the current mapping to the CSV instead. `-File`, `-Path` |
| **Import-AppGroup** | Creates AD application groups in an OU from a CSV (`Description,Name`). `-Local` creates domain-local groups; `-Dump` exports existing groups. `-File`, `-Path` |

### Files and system

| Command | Description |
|---|---|
| **Get-FileLockProcess** | Shows which processes hold a lock on a file (Windows and Linux). `-FilePath` |
| **Get-FileEncoding** | Guesses a file's encoding from its byte-order mark. ⚠️ Marked as unreliable in its own help; files without a BOM are reported as ASCII. `-FilePath` |
| **Get-SpecialFolder** | Lists all .NET special folders and their paths. |
| **Get-UserGroup** | Lists the AD groups a user belongs to. `-username` (default: current user) |
| **Get-DnsHostByAddress** | Resolves IP addresses to DNS names. `-Address` (pipeline) |
| **Set-EnUsKeyboard** | Resets the Windows language list to one language. `-LangID` (default `en-US`) |
| **Compress-ZipFile** (alias `Zip-File`) | Creates a zip from files and folders (folder contents keep relative paths). Returns the zip path. `-SourcePath`, `-ZipPath`, `-CompressionLevel` |
| **Expand-ZipFile** (alias `Unzip-File`) | Extracts a zip, by default to a folder named after it next to the file. Returns the folder path. `-Path`, `-DestinationPath` |
| **Reset-CsvTestCase** | Prepares Azure DevOps test-case CSV exports for re-import: clears test-case IDs and optionally sets a new Area Path. `-FilePath` or pipeline, `-AreaPath` |
| **Show-Tree** | Prints a folder tree in the console, folders first. Uses Unicode box characters in PowerShell 7 and ASCII in 5.1. `-Path` |

### Text formatting

| Command | Description |
|---|---|
| **Format-StructuredText** | Pretty-prints JSON, XML, HTML or YAML; the language is detected automatically. Keeps values exactly as written (JSON numbers and escapes, YAML comments, quoting and block scalars), never fetches external XML entities. `-InputObject` (pipeline), `-Path`, `-Language`, `-IndentSize`, `-UseTabs`, `-Detailed` |
| **Show-StructuredText** (alias `formatted`) | Same as `Format-StructuredText`, shown page by page like `more` (Space: next page, Enter: next line, Q: quit). Uses PowerShell's own pager, so non-ASCII text such as Cyrillic displays correctly. |

## Tests

Requires Pester 5+.

```powershell
Invoke-Pester .\Tests                             # everything
Invoke-Pester .\Tests -ExcludeTagFilter Web       # skip tests that download live data
```

Install `powershell-yaml` to enable the YAML data-equality checks.
