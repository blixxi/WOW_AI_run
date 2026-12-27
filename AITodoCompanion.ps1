Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Net.Http

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$ErrorActionPreference = "Stop"

# --- Config Persistence (%APPDATA%\AITodoCompanion\config.json) ---
$ConfigDir = Join-Path $env:APPDATA "AITodoCompanion"
$ConfigPath = Join-Path $ConfigDir "config.json"

function Load-Config {
    $cfg = [ordered]@{
        WowRetailPath = ""
        SelectedAccount = ""
        SelectedRegion = "US"
        ApiKey = ""
        Model = "gemini-flash-latest"
    }
    if (Test-Path $ConfigPath) {
        try {
            $json = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($json.WowRetailPath) { $cfg.WowRetailPath = $json.WowRetailPath }
            if ($json.SelectedAccount) { $cfg.SelectedAccount = $json.SelectedAccount }
            if ($json.SelectedRegion) { $cfg.SelectedRegion = $json.SelectedRegion }
            if ($json.ApiKey) { $cfg.ApiKey = $json.ApiKey }
            if ($json.Model) { $cfg.Model = $json.Model }
        } catch {}
    }
    if (-not $cfg.WowRetailPath) {
        $candidates = @(
            "C:\Program Files (x86)\World of Warcraft\_retail_",
            "C:\Program Files\World of Warcraft\_retail_",
            "D:\World of Warcraft\_retail_",
            "E:\World of Warcraft\_retail_"
        )
        foreach ($c in $candidates) {
            if (Test-Path $c) { $cfg.WowRetailPath = $c; break }
        }
    }
    return $cfg
}

function Save-Config($cfg) {
    if (-not (Test-Path $ConfigDir)) {
        New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    }
    $cfg | ConvertTo-Json -Depth 4 | Set-Content -Path $ConfigPath -Encoding UTF8
}

# --- Lua SavedVariables Parser & Writer ---
function Get-LuaBracedBlock($text, $openBraceIndex) {
    $depth = 0
    $inString = $false
    $escape = $false
    for ($i = $openBraceIndex; $i -lt $text.Length; $i++) {
        $ch = $text[$i]
        if ($inString) {
            if ($escape) { $escape = $false }
            elseif ($ch -eq '\') { $escape = $true }
            elseif ($ch -eq '"') { $inString = $false }
            continue
        }
        if ($ch -eq '"') { $inString = $true }
        elseif ($ch -eq '{') { $depth++ }
        elseif ($ch -eq '}') {
            $depth--
            if ($depth -eq 0) {
                return $text.Substring($openBraceIndex + 1, $i - $openBraceIndex - 1), $i
            }
        }
    }
    return "", $openBraceIndex
}

function Get-LuaKeyTableBody($text, $keyName) {
    $pattern = '\["' + [regex]::Escape($keyName) + '"\]\s*=\s*\{'
    $m = [regex]::Match($text, $pattern)
    if (-not $m.Success) { return "" }
    $openIdx = $m.Index + $m.Length - 1
    $body, $null = Get-LuaBracedBlock $text $openIdx
    return $body
}

function Parse-ATTZoneCategory($raw, $keyName) {
    $block = Get-LuaKeyTableBody $raw $keyName
    if (-not $block) { return $null }

    $zone = if ($block -match '\["zone"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
    $mapID = if ($block -match '\["mapID"\]\s*=\s*(\d+)') { [int]$Matches[1] } else { 0 }
    $total = if ($block -match '\["total"\]\s*=\s*(\d+)') { [int]$Matches[1] } else { 0 }
    $collected = if ($block -match '\["collected"\]\s*=\s*(\d+)') { [int]$Matches[1] } else { 0 }
    $missing = @()
    $missingBody = Get-LuaKeyTableBody $block "missing"
    if ($missingBody) {
        $pos = 0
        while ($pos -lt $missingBody.Length) {
            $m = [regex]::Match($missingBody.Substring($pos), '\{')
            if (-not $m.Success) { break }
            $openIdx = $pos + $m.Index
            $mBody, $endIdx = Get-LuaBracedBlock $missingBody $openIdx
            $pos = $endIdx + 1
            $mId = if ($mBody -match '\["itemID"\]\s*=\s*(\d+)') { $Matches[1] } else { "" }
            $mName = if ($mBody -match '\["name"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
            if ($mId -and $mName) {
                $missing += [PSCustomObject]@{ ItemID = $mId; Name = $mName }
            }
        }
    }
    if ($total -gt 0) {
        return [PSCustomObject]@{
            Zone      = $zone
            MapID     = $mapID
            Total     = $total
            Collected = $collected
            Missing   = $missing
        }
    }
    return $null
}

function Parse-AITodoLua($filePath, $regionFilter = "Alle") {
    $result = @{
        Chars       = @()
        Tasks       = @()
        ZoneDrops   = $null
        ZoneVendors = $null
        Raw         = ""
    }
    if (-not (Test-Path $filePath)) { return $result }

    $raw = [System.IO.File]::ReadAllText($filePath, [System.Text.Encoding]::UTF8)
    $result.Raw = $raw

    # Parse chars block using brace counting
    $charsBlock = Get-LuaKeyTableBody $raw "chars"
    if ($charsBlock) {
        $pos = 0
        while ($pos -lt $charsBlock.Length) {
            $m = [regex]::Match($charsBlock.Substring($pos), '\["([^"]+)"\]\s*=\s*\{')
            if (-not $m.Success) { break }
            $key = $m.Groups[1].Value
            $openIdx = $pos + $m.Index + $m.Length - 1
            $body, $endIdx = Get-LuaBracedBlock $charsBlock $openIdx
            $pos = $endIdx + 1

            $region = if ($body -match '\["region"\]\s*=\s*"([^"]*)"') { $Matches[1] } elseif ($key -match '^([A-Z]{2}):') { $Matches[1] } else { "" }
            $name = if ($body -match '\["name"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { $key }
            $realm = if ($body -match '\["realm"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
            $class = if ($body -match '\["class"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
            $race = if ($body -match '\["race"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
            $level = if ($body -match '\["level"\]\s*=\s*(\d+)') { [int]$Matches[1] } else { 1 }
            $zone = if ($body -match '\["zone"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
            $mapID = if ($body -match '\["mapID"\]\s*=\s*(\d+)') { [int]$Matches[1] } else { 0 }
            $inRun = ($body -match '\["inRun"\]\s*=\s*true')

            $profs = @()
            $profBody = Get-LuaKeyTableBody $body "professions"
            if ($profBody) {
                $profMatches = [regex]::Matches($profBody, '"([^"]+)"')
                foreach ($pm in $profMatches) { $profs += $pm.Groups[1].Value }
            }

            $reps = @()
            $repBody = Get-LuaKeyTableBody $body "reps"
            if ($repBody) {
                $repMatches = [regex]::Matches($repBody, '"([^"]+)"')
                foreach ($rm in $repMatches) { $reps += $rm.Groups[1].Value }
            }

            $result.Chars += [PSCustomObject]@{
                Key         = $key
                Region      = $region
                Name        = $name
                Realm       = $realm
                Class       = $class
                Race        = $race
                Level       = $level
                Zone        = $zone
                MapID       = $mapID
                Professions = ($profs -join ", ")
                Reps        = ($reps -join "; ")
                InRun       = $inRun
            }
        }
    }

    # Parse tasks block (prefer tasksByRegion[regionFilter], fallback to legacy tasks)
    $tasksBlock = ""
    if ($regionFilter -and $regionFilter -ne "Alle") {
        $byReg = Get-LuaKeyTableBody $raw "tasksByRegion"
        if ($byReg) {
            $tasksBlock = Get-LuaKeyTableBody $byReg $regionFilter
        }
    }
    if (-not $tasksBlock) {
        $tasksBlock = Get-LuaKeyTableBody $raw "tasks"
    }
    if ($tasksBlock) {
        $pos = 0
        while ($pos -lt $tasksBlock.Length) {
            $m = [regex]::Match($tasksBlock.Substring($pos), '\{')
            if (-not $m.Success) { break }
            $openIdx = $pos + $m.Index
            $body, $endIdx = Get-LuaBracedBlock $tasksBlock $openIdx
            $pos = $endIdx + 1

            $type = if ($body -match '\["type"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "MANUAL" }
            $title = if ($body -match '\["title"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
            $note = if ($body -match '\["note"\]\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
            $refId = if ($body -match '\["refId"\]\s*=\s*(\d+)') { $Matches[1] } else { "" }
            $done = ($body -match '\["autoDone"\]\s*=\s*true') -or ($body -match '\["manualDone"\]\s*=\s*true')

            if ($title) {
                $result.Tasks += [PSCustomObject]@{
                    Type  = $type
                    RefId = $refId
                    Title = $title
                    Note  = $note
                    Done  = $done
                }
            }
        }
    }

    if ($regionFilter -and $regionFilter -ne "Alle") {
        $zdByReg = Get-LuaKeyTableBody $raw "zoneDropsByRegion"
        if ($zdByReg) { $result.ZoneDrops = Parse-ATTZoneCategory $zdByReg $regionFilter }
        $zvByReg = Get-LuaKeyTableBody $raw "zoneVendorsByRegion"
        if ($zvByReg) { $result.ZoneVendors = Parse-ATTZoneCategory $zvByReg $regionFilter }
    }
    if (-not $result.ZoneDrops) { $result.ZoneDrops = Parse-ATTZoneCategory $raw "zoneDrops" }
    if (-not $result.ZoneVendors) { $result.ZoneVendors = Parse-ATTZoneCategory $raw "zoneVendors" }

    return $result
}

function Write-PendingImportToLua($filePath, $todoText, $charsState, $regionFilter = "Alle", $targetTab = "RUN") {
    if (-not (Test-Path $filePath)) {
        throw "AITodo.lua nicht gefunden: $filePath"
    }
    $raw = [System.IO.File]::ReadAllText($filePath, [System.Text.Encoding]::UTF8)

    # Update inRun flags for known characters
    foreach ($c in $charsState) {
        $escapedKey = [regex]::Escape($c.Key)
        $val = if ($c.InRun) { "true" } else { "false" }
        $pattern = '(\["' + $escapedKey + '"\]\s*=\s*\{(?s).*?\["inRun"\]\s*=\s*)(true|false)'
        if ($raw -match $pattern) {
            $raw = [regex]::Replace($raw, $pattern, '${1}' + $val, 1)
        }
    }

    # Write or replace pendingImport (per-region for RUN, per-char for DAILY/WEEKLY)
    if ($todoText -and $todoText.Trim() -ne "") {
        $safeText = $todoText.Replace("]=]", "] =]")
        if ($targetTab -eq "DAILY" -or $targetTab -eq "WEEKLY") {
            $selectedChars = @($charsState | Where-Object { $_.InRun })
            if ($selectedChars.Count -eq 0) {
                throw "Bitte mindestens einen Run-Charakter fuer $targetTab anhaken."
            }
            foreach ($sc in $selectedChars) {
                $ck = $sc.Key
                $escCk = [regex]::Escape($ck)
                $tabEntry = "`t`t`t[`"$targetTab`"] = [=[`n$safeText`n]=],"
                if ($raw -match '\["pendingImportByChar"\]\s*=\s*\{') {
                    if ($raw -match '(\["pendingImportByChar"\]\s*=\s*\{(?s).*?\["' + $escCk + '"\]\s*=\s*\{)') {
                        $patTab = '(\["pendingImportByChar"\]\s*=\s*\{(?s).*?\["' + $escCk + '"\]\s*=\s*\{(?s).*?)\["' + $targetTab + '"\]\s*=\s*(\[=\[(?s).*?\]=\]|"[^"]*"),?'
                        if ($raw -match $patTab) {
                            $raw = [regex]::Replace($raw, $patTab, "`$1`t[`"$targetTab`"] = [=[`n$safeText`n]=],", 1)
                        } else {
                            $raw = [regex]::Replace($raw, '(\["pendingImportByChar"\]\s*=\s*\{(?s).*?\["' + $escCk + '"\]\s*=\s*\{)', "`$1`n$tabEntry", 1)
                        }
                    } else {
                        $charBlock = "`t`t[`"$ck`"] = {`n$tabEntry`n`t`t},"
                        $raw = [regex]::Replace($raw, '(\["pendingImportByChar"\]\s*=\s*\{)', "`$1`n$charBlock", 1)
                    }
                } else {
                    $fullBlock = "`t[`"pendingImportByChar`"] = {`n`t`t[`"$ck`"] = {`n$tabEntry`n`t`t},`n`t},"
                    $raw = [regex]::Replace($raw, '(AITodoDB\s*=\s*\{)', "`$1`n$fullBlock", 1)
                }
            }
        } elseif ($regionFilter -and $regionFilter -ne "Alle") {
            $entry = "`t[`"$regionFilter`"] = [=[`n$safeText`n]=],"
            if ($raw -match '\["pendingImportByRegion"\]\s*=\s*\{') {
                $pendingEntry = "`t`t[`"$regionFilter`"] = [=[`n$safeText`n]=],"
                if ($raw -match '(\["pendingImportByRegion"\]\s*=\s*\{(?s).*?)\["' + [regex]::Escape($regionFilter) + '"\]\s*=\s*(\[=\[(?s).*?\]=\]|"[^"]*"),?') {
                    $raw = [regex]::Replace($raw, '(\["pendingImportByRegion"\]\s*=\s*\{(?s).*?)\["' + [regex]::Escape($regionFilter) + '"\]\s*=\s*(\[=\[(?s).*?\]=\]|"[^"]*"),?', "`$1$pendingEntry", 1)
                } else {
                    $raw = [regex]::Replace($raw, '(\["pendingImportByRegion"\]\s*=\s*\{)', "`$1`n$pendingEntry", 1)
                }
            } else {
                $block = "`t[`"pendingImportByRegion`"] = {`n`t`t[`"$regionFilter`"] = [=[`n$safeText`n]=],`n`t},"
                $raw = [regex]::Replace($raw, '(AITodoDB\s*=\s*\{)', "`$1`n$block", 1)
            }
        } else {
            $pendingEntry = "`t[`"pendingImport`"] = [=[`n$safeText`n]=],"
            if ($raw -match '\["pendingImport"\]\s*=\s*(\[=\[(?s).*?\]=\]|"[^"]*"),?') {
                $raw = [regex]::Replace($raw, '\t?\["pendingImport"\]\s*=\s*(\[=\[(?s).*?\]=\]|"[^"]*"),?', $pendingEntry, 1)
            } else {
                $raw = [regex]::Replace($raw, '(AITodoDB\s*=\s*\{)', "`$1`n$pendingEntry", 1)
            }
        }
    }

    [System.IO.File]::WriteAllText($filePath, $raw, [System.Text.Encoding]::UTF8)
}

function Build-FullPrompt($parsedData, $selectedChars, $userRequest, $targetTab = "RUN", $factionFocus = "", $repStanding = "") {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("Du bist ein WoW Retail AllTheThings (ATT) Fresh-Account Completionist Coach.")
    [void]$sb.AppendLine("Antworte AUSSCHLIESSLICH mit der Aufgabenliste in einem ```text Codeblock im exakten AITodo-Format (keine Einleitung, keine Erklaerungen ausserhalb des Codeblocks).")
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("Erlaubtes Format pro Zeile:")
    [void]$sb.AppendLine("- [Q:QuestID] [WP:MapID:X:Y] Kurzer Titel | Schritt-fuer-Schritt Hinweis (Annahme -> Erfuellung -> Abgabe)")
    [void]$sb.AppendLine("- [A:AchievementID] Kurzer Titel | Hinweis")
    [void]$sb.AppendLine("- [M:MountID] Mount-Name | Quelle")
    [void]$sb.AppendLine("- [P:SpeciesID] Pet-Name | Quelle")
    [void]$sb.AppendLine("- [T:ItemID] Toy-Name | Quelle")
    [void]$sb.AppendLine("- [TM:ItemID] Transmog-Name | Quelle")
    [void]$sb.AppendLine("- [I:ItemID] Item-Name | Quelle")
    [void]$sb.AppendLine("- [REP:FactionID] Fraktion / Ruf-Ziel | Hinweis")
    [void]$sb.AppendLine("- Manuelle Aufgabe | Hinweis")
    [void]$sb.AppendLine("Strukturiere die Liste mit '# Hauptgruppe / Fraktionsname' als Obermenue und '## Untergruppe' (z. B. '## Vorquests', '## Dailies: ...') darunter. [WP:MapID:X:Y] ist optional, wenn genaue Koordinaten bekannt sind.")
    [void]$sb.AppendLine("Falls eine Quest/Daily erst ab einer bestimmten Rufstufe verfuegbar ist, fuege [REQREP:FactionID:Stufe] vor dem Titel ein (1=Hasserfuellt, 2=Feindselig, 3=Unfreundlich, 4=Neutral, 5=Freundlich, 6=Wohlwollend, 7=Respektvoll, 8=Ehrfuerchtig) - das Addon blendet sie automatisch aus, bis der Ruf erreicht ist.")
    [void]$sb.AppendLine("Falls eine Fraktion oder Daily eine einmalige Vorquest-Reihe benoetigt: fuege zuerst eine Untergruppe '## Vorquests (einmalig)' mit allen noetigen [Q:QuestID] Schritten ein und tagge abhaengige Dailies mit [PREQ:LetzteVorquestID] (das Addon blendet die Dailies aus, bis die Vorquest erledigt ist).")
    [void]$sb.AppendLine("Ziel-Tab in AITodo: $targetTab")
    if ($factionFocus -and $factionFocus -ne "Frei / Keine") {
        $standingNote = if ($repStanding -and $repStanding -ne "Auto (aus WoW)") { " (Aktuelle Rufstufe: $repStanding)" } else { "" }
        [void]$sb.AppendLine("Fraktions-Fokus fuer Dailies/Ruf: $factionFocus$standingNote")
    }
    [void]$sb.AppendLine("")

    [void]$sb.AppendLine("=== AKTIVE RUN-CHARAKTERE ===")
    if ($selectedChars.Count -eq 0) {
        [void]$sb.AppendLine("(Noch keine Run-Charaktere ausgewaehlt)")
    } else {
        foreach ($c in $selectedChars) {
            $profStr = if ($c.Professions) { " | Berufe: $($c.Professions)" } else { "" }
            $repStr = if ($c.Reps) { " | Ruf: $($c.Reps)" } else { "" }
            [void]$sb.AppendLine("- $($c.Key): Level $($c.Level) $($c.Race) $($c.Class) in $($c.Zone) (MapID: $($c.MapID))$profStr$repStr")
        }
    }
    [void]$sb.AppendLine("")

    [void]$sb.AppendLine("=== AKTUELLER TODO-STATUS ===")
    if ($parsedData.Tasks.Count -eq 0) {
        [void]$sb.AppendLine("(Noch keine Aufgaben vorhanden)")
    } else {
        foreach ($t in $parsedData.Tasks) {
            if ($t.Type -eq "HEADER") {
                [void]$sb.AppendLine("# $($t.Title)")
            } else {
                $mark = if ($t.Done) { "[x]" } else { "[ ]" }
                $tag = if ($t.Type -ne "MANUAL" -and $t.RefId) { "[$($t.Type):$($t.RefId)] " } else { "" }
                $note = if ($t.Note) { " | $($t.Note)" } else { "" }
                [void]$sb.AppendLine("- $mark $tag$($t.Title)$note")
            }
        }
    }
    [void]$sb.AppendLine("")
    if ($parsedData.ZoneDrops -and $parsedData.ZoneDrops.Total -gt 0) {
        $zd = $parsedData.ZoneDrops
        [void]$sb.AppendLine("=== ATT ZONEN-DROPS ($($zd.Zone) / MapID $($zd.MapID): $($zd.Collected)/$($zd.Total) gesammelt) ===")
        $limit = [Math]::Min($zd.Missing.Count, 20)
        for ($i = 0; $i -lt $limit; $i++) {
            $mi = $zd.Missing[$i]
            [void]$sb.AppendLine("- [TM:$($mi.ItemID)] $($mi.Name)")
        }
        [void]$sb.AppendLine("")
    }
    if ($parsedData.ZoneVendors -and $parsedData.ZoneVendors.Total -gt 0) {
        $zv = $parsedData.ZoneVendors
        [void]$sb.AppendLine("=== ATT HAENDLER ($($zv.Zone) / MapID $($zv.MapID): $($zv.Collected)/$($zv.Total) gesammelt) ===")
        $limit = [Math]::Min($zv.Missing.Count, 20)
        for ($i = 0; $i -lt $limit; $i++) {
            $mi = $zv.Missing[$i]
            [void]$sb.AppendLine("- [TM:$($mi.ItemID)] $($mi.Name)")
        }
        [void]$sb.AppendLine("")
    }
    [void]$sb.AppendLine("=== ANFRAGE ===")
    [void]$sb.AppendLine($userRequest)

    return $sb.ToString()
}

# --- Modern Dark WPF XAML ---
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="AITodo Companion - WoW ATT Run Assistant"
        Height="720" Width="1040" MinHeight="600" MinWidth="860"
        WindowStartupLocation="CenterScreen"
        Background="#0F1218" Foreground="#F1F5F9"
        FontFamily="Segoe UI">

    <Window.Resources>
        <Style TargetType="TextBlock">
            <Setter Property="Foreground" Value="#F1F5F9"/>
        </Style>

        <Style x:Key="CardStyle" TargetType="Border">
            <Setter Property="Background" Value="#171C26"/>
            <Setter Property="BorderBrush" Value="#262E3D"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CornerRadius" Value="8"/>
            <Setter Property="Padding" Value="14"/>
        </Style>

        <Style x:Key="InputBoxStyle" TargetType="TextBox">
            <Setter Property="Background" Value="#0B0E14"/>
            <Setter Property="Foreground" Value="#F1F5F9"/>
            <Setter Property="BorderBrush" Value="#2B3547"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="8,6"/>
            <Setter Property="CaretBrush" Value="#38BDF8"/>
            <Setter Property="SelectionBrush" Value="#38BDF8"/>
        </Style>

        <Style x:Key="BtnSecondary" TargetType="Button">
            <Setter Property="Background" Value="#1E2533"/>
            <Setter Property="Foreground" Value="#E2E8F0"/>
            <Setter Property="BorderBrush" Value="#334155"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,6"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter Property="Background" Value="#2A3447"/>
                                <Setter Property="BorderBrush" Value="#38BDF8"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="BtnPrimary" TargetType="Button" BasedOn="{StaticResource BtnSecondary}">
            <Setter Property="Background" Value="#0284C7"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#38BDF8"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Style.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter Property="Background" Value="#0EA5E9"/>
                </Trigger>
            </Style.Triggers>
        </Style>

        <Style x:Key="BtnChip" TargetType="Button" BasedOn="{StaticResource BtnSecondary}">
            <Setter Property="Padding" Value="9,4"/>
            <Setter Property="FontSize" Value="11.5"/>
            <Setter Property="Background" Value="#131822"/>
        </Style>
    </Window.Resources>

    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <!-- Top Bar -->
        <Border Grid.Row="0" Style="{StaticResource CardStyle}" Margin="0,0,0,12" Padding="14,10">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>

                <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,20,0">
                    <StackPanel Orientation="Horizontal">
                        <TextBlock Text="AITodo" FontSize="18" FontWeight="Bold" Foreground="#38BDF8"/>
                        <TextBlock Text=" Companion" FontSize="18" FontWeight="SemiBold" Foreground="#F1F5F9"/>
                    </StackPanel>
                    <StackPanel Orientation="Horizontal">
                        <TextBlock Text="Fresh-Account ATT Run &amp; Gemini Assistant" FontSize="11.5" Foreground="#94A3B8"/>
                        <TextBlock x:Name="TxtAttStatus" Text="" FontSize="11.5" FontWeight="SemiBold" Margin="8,0,0,0"/>
                    </StackPanel>
                </StackPanel>

                <Grid Grid.Column="1" VerticalAlignment="Center">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="150"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="72"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <TextBlock Grid.Column="0" Text="WoW _retail_:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="0,0,8,0"/>
                    <TextBox x:Name="TxtWowPath" Grid.Column="1" Style="{StaticResource InputBoxStyle}" VerticalAlignment="Center"/>
                    <Button x:Name="BtnBrowse" Grid.Column="2" Content="..." Style="{StaticResource BtnSecondary}" Margin="6,0,12,0" Width="34"/>

                    <TextBlock Grid.Column="3" Text="Account:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="0,0,6,0"/>
                    <ComboBox x:Name="CmbAccount" Grid.Column="4" VerticalAlignment="Center" Height="28"
                              Background="#0B0E14" Foreground="#0F1218" BorderBrush="#2B3547"/>

                    <TextBlock Grid.Column="5" Text="Region:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="10,0,6,0"/>
                    <ComboBox x:Name="CmbRegion" Grid.Column="6" VerticalAlignment="Center" Height="28"
                              Background="#0B0E14" Foreground="#0F1218" BorderBrush="#2B3547">
                        <ComboBoxItem Content="US" IsSelected="True"/>
                        <ComboBoxItem Content="EU"/>
                        <ComboBoxItem Content="Alle"/>
                    </ComboBox>

                    <Button x:Name="BtnReloadLua" Grid.Column="7" Content="R" ToolTip="SavedVariables neu laden"
                            Style="{StaticResource BtnSecondary}" Margin="6,0,0,0" Width="34"/>
                    <Button x:Name="BtnSyncAddon" Grid.Column="8" Content="Sync" ToolTip="AITodo-Ordner nach WoW AddOns kopieren"
                            Style="{StaticResource BtnPrimary}" Margin="6,0,0,0" Padding="10,6"/>
                </Grid>
            </Grid>
        </Border>

        <!-- Main 2-Column Content -->
        <Grid Grid.Row="1">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="340"/>
                <ColumnDefinition Width="12"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>

            <!-- Left Column -->
            <Grid Grid.Column="0">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="12"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="12"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <!-- Gemini Settings -->
                <Border Grid.Row="0" Style="{StaticResource CardStyle}">
                    <StackPanel>
                        <Grid Margin="0,0,0,8">
                            <TextBlock Text="Gemini API" FontSize="13.5" FontWeight="SemiBold" Foreground="#38BDF8" VerticalAlignment="Center"/>
                            <Button x:Name="BtnGetApiKey" Content="API-Key holen" Style="{StaticResource BtnChip}" HorizontalAlignment="Right" ToolTip="Oeffnet Google AI Studio im Browser"/>
                        </Grid>
                        <TextBlock Text="API-Key (wird lokal in %APPDATA% gespeichert)" FontSize="11" Foreground="#94A3B8" Margin="0,0,0,4"/>
                        <PasswordBox x:Name="PwdApiKey" Background="#0B0E14" Foreground="#F1F5F9" BorderBrush="#2B3547" BorderThickness="1" Padding="8,5" Margin="0,0,0,8"/>

                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="0" Text="Modell:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="0,0,8,0"/>
                            <ComboBox x:Name="CmbModel" Grid.Column="1" Height="26">
                                <ComboBoxItem Content="gemini-flash-latest" IsSelected="True"/>
                                <ComboBoxItem Content="gemini-pro-latest"/>
                                <ComboBoxItem Content="gemini-2.5-flash"/>
                                <ComboBoxItem Content="gemini-2.5-pro"/>
                            </ComboBox>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- Run Characters -->
                <Border Grid.Row="2" Style="{StaticResource CardStyle}">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                        </Grid.RowDefinitions>

                        <TextBlock Grid.Row="0" Text="Run-Charaktere (AITodoDB.chars)" FontSize="13.5" FontWeight="SemiBold" Foreground="#38BDF8"/>
                        <TextBlock Grid.Row="1" Text="Nur angehakte Chars werden an Gemini gesendet (AH-Twinks abhaken)." FontSize="11" Foreground="#94A3B8" TextWrapping="Wrap" Margin="0,2,0,8"/>

                        <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto">
                            <StackPanel x:Name="PanelChars"/>
                        </ScrollViewer>
                    </Grid>
                </Border>

                <!-- Current Tasks Summary -->
                <Border Grid.Row="4" Style="{StaticResource CardStyle}">
                    <StackPanel>
                        <Grid Margin="0,0,0,6">
                            <TextBlock Text="In-Game Status" FontSize="13.5" FontWeight="SemiBold" Foreground="#38BDF8"/>
                            <TextBlock x:Name="TxtTaskProgress" Text="0/0" HorizontalAlignment="Right" FontWeight="SemiBold" Foreground="#4ADE80"/>
                        </Grid>
                        <TextBlock x:Name="TxtTaskSummary" Text="Keine SavedVariables geladen." FontSize="11.5" Foreground="#94A3B8" TextWrapping="Wrap" MaxHeight="72"/>
                    </StackPanel>
                </Border>
            </Grid>

            <!-- Right Column -->
            <Grid Grid.Column="2">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="12"/>
                    <RowDefinition Height="*"/>
                </Grid.RowDefinitions>

                <!-- Prompt Card -->
                <Border Grid.Row="0" Style="{StaticResource CardStyle}">
                    <StackPanel>
                        <Grid Margin="0,0,0,8">
                            <TextBlock Text="Anfrage an Gemini" FontSize="13.5" FontWeight="SemiBold" Foreground="#38BDF8" VerticalAlignment="Center"/>
                            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                                <Button x:Name="BtnPresetNext10" Content="N&#228;chste 10" Style="{StaticResource BtnChip}" Margin="0,0,6,0"/>
                                <Button x:Name="BtnPresetZone" Content="Zone" Style="{StaticResource BtnChip}" Margin="0,0,6,0"/>
                                <Button x:Name="BtnPresetDaily" Content="Daily / Weekly" Style="{StaticResource BtnChip}" Margin="0,0,6,0"/>
                                <Button x:Name="BtnPresetProf" Content="Berufe" Style="{StaticResource BtnChip}" Margin="0,0,10,0"/>
                                <TextBlock Text="Tab:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="0,0,5,0"/>
                                <ComboBox x:Name="CmbTargetTab" Width="76" Height="24">
                                    <ComboBoxItem Content="RUN" IsSelected="True"/>
                                    <ComboBoxItem Content="DAILY"/>
                                    <ComboBoxItem Content="WEEKLY"/>
                                </ComboBox>
                            </StackPanel>
                        </Grid>

                        <Grid x:Name="PanelDailyOptions" Margin="0,0,0,8" Visibility="Collapsed">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="105"/>
                                <ColumnDefinition Width="10"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="10"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="118"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="0" Text="Erweiterung:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="0,0,6,0"/>
                            <ComboBox x:Name="CmbExpansion" Grid.Column="1" Height="24">
                                <ComboBoxItem Content="Alle" IsSelected="True"/>
                                <ComboBoxItem Content="Classic"/>
                                <ComboBoxItem Content="TBC"/>
                                <ComboBoxItem Content="WotLK"/>
                            </ComboBox>
                            <TextBlock Grid.Column="3" Text="Fraktion:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="0,0,6,0"/>
                            <ComboBox x:Name="CmbFactionFocus" Grid.Column="4" Height="24" IsEditable="True"/>
                            <TextBlock Grid.Column="6" Text="Ruf:" VerticalAlignment="Center" Foreground="#94A3B8" Margin="0,0,6,0"/>
                            <ComboBox x:Name="CmbRepStanding" Grid.Column="7" Height="24">
                                <ComboBoxItem Content="Auto (aus WoW)" IsSelected="True"/>
                                <ComboBoxItem Content="Hasserfuellt"/>
                                <ComboBoxItem Content="Feindselig"/>
                                <ComboBoxItem Content="Unfreundlich"/>
                                <ComboBoxItem Content="Neutral"/>
                                <ComboBoxItem Content="Freundlich"/>
                                <ComboBoxItem Content="Wohlwollend"/>
                                <ComboBoxItem Content="Respektvoll"/>
                                <ComboBoxItem Content="Ehrfuerchtig"/>
                            </ComboBox>
                        </Grid>

                        <TextBox x:Name="TxtPrompt" Style="{StaticResource InputBoxStyle}" Height="74"
                                 TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto"
                                 Text="Gib mir die n&#228;chsten 10 sinnvollen Aufgaben f&#252;r meinen Fresh-Account ATT-Run."/>

                        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,10,0,0">
                            <Button x:Name="BtnCopyPrompt" Content="Prompt kopieren (Web-Chat)" Style="{StaticResource BtnSecondary}" Margin="0,0,8,0"/>
                            <Button x:Name="BtnAskGemini" Content="* Mit Gemini generieren" Style="{StaticResource BtnPrimary}"/>
                        </StackPanel>
                    </StackPanel>
                </Border>

                <!-- Result Card -->
                <Border Grid.Row="2" Style="{StaticResource CardStyle}">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <TextBlock Grid.Row="0" Text="Ergebnis (AITodo Import-Format)" FontSize="13.5" FontWeight="SemiBold" Foreground="#38BDF8" Margin="0,0,0,8"/>

                        <TextBox x:Name="TxtResult" Grid.Row="1" Style="{StaticResource InputBoxStyle}"
                                 FontFamily="Consolas" FontSize="12"
                                 TextWrapping="NoWrap" AcceptsReturn="True"
                                 VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"/>

                        <Grid Grid.Row="2" Margin="0,10,0,0">
                            <TextBlock Text="Hinweis: Direktes Schreiben in AITodo.lua nur nutzen, wenn du ausgeloggt / in der Charakterauswahl bist."
                                       FontSize="11" Foreground="#94A3B8" VerticalAlignment="Center" TextWrapping="Wrap" MaxWidth="360" HorizontalAlignment="Left"/>
                            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                                <Button x:Name="BtnCopyResult" Content="In Zwischenablage" Style="{StaticResource BtnSecondary}" Margin="0,0,8,0"/>
                                <Button x:Name="BtnWriteLua" Content="In AITodo.lua schreiben" Style="{StaticResource BtnPrimary}"/>
                            </StackPanel>
                        </Grid>
                    </Grid>
                </Border>
            </Grid>
        </Grid>

        <!-- Status Bar -->
        <TextBlock x:Name="TxtStatus" Grid.Row="2" Text="Bereit." FontSize="11.5" Foreground="#94A3B8" Margin="4,10,0,0"/>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

# Bind Controls
$TxtWowPath      = $window.FindName("TxtWowPath")
$TxtAttStatus    = $window.FindName("TxtAttStatus")
$BtnBrowse       = $window.FindName("BtnBrowse")
$CmbAccount      = $window.FindName("CmbAccount")
$CmbRegion       = $window.FindName("CmbRegion")
$BtnReloadLua    = $window.FindName("BtnReloadLua")
$BtnSyncAddon    = $window.FindName("BtnSyncAddon")
$BtnGetApiKey    = $window.FindName("BtnGetApiKey")
$PwdApiKey       = $window.FindName("PwdApiKey")
$CmbModel        = $window.FindName("CmbModel")
$PanelChars      = $window.FindName("PanelChars")
$TxtTaskProgress = $window.FindName("TxtTaskProgress")
$TxtTaskSummary  = $window.FindName("TxtTaskSummary")
$BtnPresetNext10 = $window.FindName("BtnPresetNext10")
$BtnPresetZone   = $window.FindName("BtnPresetZone")
$BtnPresetDaily  = $window.FindName("BtnPresetDaily")
$BtnPresetProf   = $window.FindName("BtnPresetProf")
$PanelDailyOptions = $window.FindName("PanelDailyOptions")
$CmbTargetTab    = $window.FindName("CmbTargetTab")
$CmbExpansion    = $window.FindName("CmbExpansion")
$CmbFactionFocus = $window.FindName("CmbFactionFocus")
$CmbRepStanding  = $window.FindName("CmbRepStanding")

$script:FactionsByExpansion = [ordered]@{
    "Classic" = @(
        "Argentumdaemmerung",
        "Zirkel des Cenarius",
        "Thoriumbruderschaft",
        "Holzschlundfeste",
        "Dampfdruckkartell (Beutebucht / Gadgetzan)",
        "Blutsegelbukaniere",
        "Wintersaeblerausbilder / Gifthautravasaurus"
    )
    "TBC" = @(
        "Netherschwingen",
        "Himmelswache der Sha'tari",
        "Ogri'la",
        "Zerschmetterte Sonne",
        "Expedition des Cenarius",
        "Sporeggar",
        "Konsortium",
        "Kurenai / Mag'har",
        "Die Aldor / Die Seher",
        "Ehrenfeste / Thrallmar",
        "Unteres Viertel",
        "Die Sha'tar",
        "Hueter der Zeit",
        "Das Violette Auge"
    )
    "WotLK" = @(
        "Argentumturnier (Silberbund / Sonnenhaescher)",
        "Die Soehne Hodirs",
        "Die Orakel",
        "Stamm der Wildherzen",
        "Die Kalu'ak",
        "Kirin Tor",
        "Wyrmruhpakt",
        "Ritter der Schwarzen Klinge",
        "Argentumkreuzzug",
        "Vorhut der Allianz / Expedition der Horde"
    )
}

function Refresh-FactionList {
    $exp = if ($CmbExpansion.SelectedItem) { [string]$CmbExpansion.SelectedItem.Content } else { "Alle" }
    $CmbFactionFocus.Items.Clear()
    $CmbFactionFocus.Items.Add("Frei / Keine") | Out-Null
    if ($exp -eq "Alle") {
        foreach ($k in $script:FactionsByExpansion.Keys) {
            foreach ($f in $script:FactionsByExpansion[$k]) {
                $CmbFactionFocus.Items.Add("[$k] $f") | Out-Null
            }
        }
    } elseif ($script:FactionsByExpansion.Contains($exp)) {
        foreach ($f in $script:FactionsByExpansion[$exp]) {
            $CmbFactionFocus.Items.Add($f) | Out-Null
        }
    }
    $CmbFactionFocus.SelectedIndex = 0
}

function Update-DailyOptionsVisibility {
    $tTab = if ($CmbTargetTab.SelectedItem) { [string]$CmbTargetTab.SelectedItem.Content } else { "RUN" }
    if ($tTab -eq "DAILY" -or $tTab -eq "WEEKLY") {
        $PanelDailyOptions.Visibility = [System.Windows.Visibility]::Visible
    } else {
        $PanelDailyOptions.Visibility = [System.Windows.Visibility]::Collapsed
    }
}

Refresh-FactionList
Update-DailyOptionsVisibility

$CmbExpansion.Add_SelectionChanged({ Refresh-FactionList })
$CmbTargetTab.Add_SelectionChanged({ Update-DailyOptionsVisibility })
$TxtPrompt       = $window.FindName("TxtPrompt")
$BtnCopyPrompt   = $window.FindName("BtnCopyPrompt")
$BtnAskGemini    = $window.FindName("BtnAskGemini")
$TxtResult       = $window.FindName("TxtResult")
$BtnCopyResult   = $window.FindName("BtnCopyResult")
$BtnWriteLua     = $window.FindName("BtnWriteLua")
$TxtStatus       = $window.FindName("TxtStatus")

$script:Config = Load-Config
$script:ParsedData = @{ Chars = @(); Tasks = @(); Raw = "" }
$script:CharCheckBoxes = @()
$script:CurrentLuaPath = ""

$TxtWowPath.Text = $script:Config.WowRetailPath
if ($script:Config.ApiKey) { $PwdApiKey.Password = $script:Config.ApiKey }
foreach ($item in $CmbModel.Items) {
    if ($item.Content -eq $script:Config.Model) { $CmbModel.SelectedItem = $item; break }
}
foreach ($item in $CmbRegion.Items) {
    if ($item.Content -eq $script:Config.SelectedRegion) { $CmbRegion.SelectedItem = $item; break }
}

function Set-Status($msg, $isError = $false) {
    $TxtStatus.Text = $msg
    $TxtStatus.Foreground = if ($isError) {
        [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F87171")
    } else {
        [System.Windows.Media.BrushConverter]::new().ConvertFromString("#94A3B8")
    }
}

function Check-ATTVersion {
    $testedToc = Join-Path $PSScriptRoot "AITodo\AITodo.toc"
    $testedVer = ""
    if (Test-Path $testedToc) {
        $tocText = [System.IO.File]::ReadAllText($testedToc, [System.Text.Encoding]::UTF8)
        if ($tocText -match '##\s*X-Tested-ATT-Version:\s*([^\r\n]+)') {
            $testedVer = $Matches[1].Trim()
        }
    }

    if ([string]::IsNullOrWhiteSpace($TxtWowPath.Text)) {
        $TxtAttStatus.Text = ""
        return
    }

    $attToc = Join-Path $TxtWowPath.Text "Interface\AddOns\AllTheThings\AllTheThings.toc"
    if (-not (Test-Path $attToc)) {
        $TxtAttStatus.Text = "| ATT nicht gefunden"
        $TxtAttStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#94A3B8")
        return
    }

    $attText = [System.IO.File]::ReadAllText($attToc, [System.Text.Encoding]::UTF8)
    $attVer = ""
    if ($attText -match '##\s*Version:\s*([^\r\n]+)') {
        $attVer = $Matches[1].Trim()
    }

    if ($testedVer -and $attVer) {
        if ($attVer -eq $testedVer) {
            $TxtAttStatus.Text = "| ATT v$attVer (kompatibel)"
            $TxtAttStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#4ADE80")
        } else {
            $TxtAttStatus.Text = "| ATT v$attVer (getestet: v$testedVer!)"
            $TxtAttStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#FACC15")
            Set-Status "Hinweis: AllTheThings v$attVer weicht von getesteter v$testedVer ab - bitte Integration pruefen!" $true
        }
    }
}

function Refresh-Accounts {
    Check-ATTVersion
    $CmbAccount.Items.Clear()
    if ([string]::IsNullOrWhiteSpace($TxtWowPath.Text)) {
        Set-Status "Bitte oben deinen WoW _retail_-Ordner ueber '...' auswaehlen."
        return
    }
    $wtfAcc = Join-Path $TxtWowPath.Text "WTF\Account"
    if (-not (Test-Path $wtfAcc)) {
        Set-Status "WTF\Account Ordner nicht gefunden unter: $($TxtWowPath.Text)" $true
        return
    }
    $dirs = Get-ChildItem -Path $wtfAcc -Directory | Where-Object { $_.Name -ne "SavedVariables" }
    foreach ($d in $dirs) {
        $CmbAccount.Items.Add($d.Name) | Out-Null
    }
    if ($CmbAccount.Items.Count -gt 0) {
        if ($script:Config.SelectedAccount -and ($CmbAccount.Items -contains $script:Config.SelectedAccount)) {
            $CmbAccount.SelectedItem = $script:Config.SelectedAccount
        } else {
            $CmbAccount.SelectedIndex = 0
        }
    }
}

function Load-AccountData {
    $PanelChars.Children.Clear()
    $script:CharCheckBoxes = @()

    $acc = $CmbAccount.SelectedItem
    if (-not $acc) { return }

    $luaPath = Join-Path $TxtWowPath.Text "WTF\Account\$acc\SavedVariables\AITodo.lua"
    $script:CurrentLuaPath = $luaPath

    if (-not (Test-Path $luaPath)) {
        $TxtTaskProgress.Text = "0/0"
        $TxtTaskSummary.Text = "Noch keine AITodo.lua fuer '$acc' vorhanden (erst einmal im Spiel /reload ausfuehren)."
        Set-Status "Keine AITodo.lua fuer Account '$acc' gefunden." $true
        return
    }

    $regionFilter = if ($CmbRegion.SelectedItem) { [string]$CmbRegion.SelectedItem.Content } else { "Alle" }
    $script:ParsedData = Parse-AITodoLua $luaPath $regionFilter

    $filteredChars = @($script:ParsedData.Chars | Where-Object {
        $regionFilter -eq "Alle" -or $_.Region -eq $regionFilter
    })

    if ($filteredChars.Count -eq 0) {
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Text = "Keine Charaktere fuer Region '$regionFilter' erfasst. Im Spiel einmal /reload ausfuehren."
        $tb.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#94A3B8")
        $tb.TextWrapping = "Wrap"
        $PanelChars.Children.Add($tb) | Out-Null
    } else {
        foreach ($c in $filteredChars) {
            $cb = New-Object System.Windows.Controls.CheckBox
            $cb.IsChecked = $c.InRun
            $cb.Tag = $c
            $cb.Margin = "0,0,0,6"
            $cb.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#E2E8F0")

            $regPrefix = if ($c.Region) { "[$($c.Region)] " } else { "" }
            $label = "$regPrefix$($c.Name)-$($c.Realm)  (Lvl $($c.Level) $($c.Class))"
            if ($c.Zone) { $label += "`n  $($c.Zone)" }
            if ($c.Professions) { $label += " | $($c.Professions)" }
            $cb.Content = $label

            $PanelChars.Children.Add($cb) | Out-Null
            $script:CharCheckBoxes += $cb
        }
    }

    $realTasks = @($script:ParsedData.Tasks | Where-Object { $_.Type -ne "HEADER" })
    $doneTasks = @($realTasks | Where-Object { $_.Done })
    $TxtTaskProgress.Text = "$($doneTasks.Count)/$($realTasks.Count)"

    $openPreview = @($realTasks | Where-Object { -not $_.Done } | Select-Object -First 3 | ForEach-Object { "- $($_.Title)" })
    $zdLine = ""
    if ($script:ParsedData.ZoneDrops) {
        $zd = $script:ParsedData.ZoneDrops
        $zdLine += "`nATT Zonen-Drops ($($zd.Zone)): $($zd.Collected)/$($zd.Total)"
    }
    if ($script:ParsedData.ZoneVendors) {
        $zv = $script:ParsedData.ZoneVendors
        $zdLine += "`nATT Haendler ($($zv.Zone)): $($zv.Collected)/$($zv.Total)"
    }
    if ($openPreview.Count -gt 0) {
        $TxtTaskSummary.Text = ($openPreview -join "`n") + $zdLine
    } elseif ($realTasks.Count -gt 0) {
        $TxtTaskSummary.Text = "Alle aktuellen Aufgaben erledigt!" + $zdLine
    } else {
        $TxtTaskSummary.Text = "Aktuell keine Aufgaben im Tracker." + $zdLine
    }

    Set-Status "Geladen: $luaPath ($($script:ParsedData.Chars.Count) Chars, $($realTasks.Count) Aufgaben)"
}

function Get-SelectedRunChars {
    $selected = @()
    foreach ($cb in $script:CharCheckBoxes) {
        $c = $cb.Tag
        $c.InRun = ($cb.IsChecked -eq $true)
        if ($c.InRun) { $selected += $c }
    }
    return $selected
}

function Save-CurrentConfig {
    $script:Config.WowRetailPath = $TxtWowPath.Text
    $script:Config.SelectedAccount = if ($CmbAccount.SelectedItem) { [string]$CmbAccount.SelectedItem } else { "" }
    $script:Config.SelectedRegion = if ($CmbRegion.SelectedItem) { [string]$CmbRegion.SelectedItem.Content } else { "US" }
    $script:Config.ApiKey = $PwdApiKey.Password
    $script:Config.Model = if ($CmbModel.SelectedItem) { [string]$CmbModel.SelectedItem.Content } else { "gemini-flash-latest" }
    Save-Config $script:Config
}

# Events
$BtnBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "Waehle deinen World of Warcraft\_retail_ Ordner"
    if ($TxtWowPath.Text -and (Test-Path $TxtWowPath.Text)) { $dlg.SelectedPath = $TxtWowPath.Text }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $TxtWowPath.Text = $dlg.SelectedPath
        Refresh-Accounts
        Save-CurrentConfig
    }
})

$CmbAccount.Add_SelectionChanged({
    Load-AccountData
    Save-CurrentConfig
})

$CmbRegion.Add_SelectionChanged({
    Load-AccountData
    Save-CurrentConfig
})

$BtnReloadLua.Add_Click({
    Load-AccountData
})

$BtnSyncAddon.Add_Click({
    try {
        if ([string]::IsNullOrWhiteSpace($TxtWowPath.Text)) {
            throw "Bitte zuerst oben den WoW _retail_-Ordner waehlen."
        }
        $srcDir = Join-Path $PSScriptRoot "AITodo"
        if (-not (Test-Path $srcDir)) {
            throw "Quellordner nicht gefunden: $srcDir"
        }
        $destDir = Join-Path $TxtWowPath.Text "Interface\AddOns\AITodo"
        if (-not (Test-Path $destDir)) {
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        }
        Copy-Item -Path (Join-Path $srcDir "*") -Destination $destDir -Recurse -Force
        Check-ATTVersion
        Set-Status "AITodo synchronisiert! Im Spiel jetzt /reload ausfuehren."
    } catch {
        Set-Status "Sync-Fehler: $($_.Exception.Message)" $true
    }
})

$BtnGetApiKey.Add_Click({
    Start-Process "https://aistudio.google.com/apikey"
    Set-Status "Google AI Studio im Browser geoeffnet."
})

$BtnPresetNext10.Add_Click({
    $TxtPrompt.Text = "Gib mir die naechsten 10 sinnvollen Aufgaben fuer meinen Fresh-Account ATT-Run."
})
$BtnPresetZone.Add_Click({
    $CmbTargetTab.SelectedIndex = 0
    $TxtPrompt.Text = "Welche Zone oder Questreihe sollte ich als Naechstes angehen, um effizient Level und ATT-Fortschritt zu sammeln? Gib mir 10 konkrete Aufgaben."
})
$BtnPresetDaily.Add_Click({
    $CmbTargetTab.SelectedIndex = 1
    $focus = $CmbFactionFocus.Text
    $standing = if ($CmbRepStanding.SelectedItem) { [string]$CmbRepStanding.SelectedItem.Content } else { "Auto (aus WoW)" }
    if ($focus -and $focus -ne "Frei / Keine") {
        $standInfo = if ($standing -ne "Auto (aus WoW)") { " auf Rufstufe '$standing'" } else { " passend zur aktuellen Rufstufe" }
        $TxtPrompt.Text = "Gib mir ALLE aktuell verfuegbaren Daily-Quests$standInfo fuer die Fraktion '$focus' sowie das [REP:FactionID] Ziel (ich entscheide dann selbst, welche ich davon mache). Nutze '# $focus' als Obermenue und '## ...' fuer Untergruppen (z. B. '## Vorquests (einmalig)' mit [Q:ID] und [PREQ:ID] bei abhaengigen Dailies)."
    } else {
        $TxtPrompt.Text = "Gib mir ALLE sinnvollen Daily- oder Weekly-Aufgaben, die meine aktuellen Run-Charaktere auf ihrem Level und ihrer Rufstufe bereits annehmen koennen."
    }
})
$BtnPresetProf.Add_Click({
    $TxtPrompt.Text = "Welche Berufe- oder Erfolgs-Schritte stehen mit meinen aktuellen Run-Charakteren als Naechstes an? Gib mir 10 konkrete Aufgaben."
})

$BtnCopyPrompt.Add_Click({
    $selected = Get-SelectedRunChars
    $tTab = if ($CmbTargetTab.SelectedItem) { [string]$CmbTargetTab.SelectedItem.Content } else { "RUN" }
    $fFocus = $CmbFactionFocus.Text
    $rStand = if ($CmbRepStanding.SelectedItem) { [string]$CmbRepStanding.SelectedItem.Content } else { "Auto (aus WoW)" }
    $prompt = Build-FullPrompt $script:ParsedData $selected $TxtPrompt.Text $tTab $fFocus $rStand
    [System.Windows.Clipboard]::SetText($prompt)
    Set-Status "Kompletter AI-Prompt (inkl. Run-Chars & Status) in Zwischenablage kopiert!"
})

$BtnCopyResult.Add_Click({
    if ($TxtResult.Text.Trim() -ne "") {
        [System.Windows.Clipboard]::SetText($TxtResult.Text)
        Set-Status "Aufgabenliste in Zwischenablage kopiert - im Spiel per /todo import einfuegen!"
    }
})

$BtnWriteLua.Add_Click({
    try {
        if (-not $script:CurrentLuaPath) { throw "Kein Account ausgewaehlt." }
        Get-SelectedRunChars | Out-Null
        $allChars = @($script:CharCheckBoxes | ForEach-Object { $_.Tag })
        $regionFilter = if ($CmbRegion.SelectedItem) { [string]$CmbRegion.SelectedItem.Content } else { "Alle" }
        $tTab = if ($CmbTargetTab.SelectedItem) { [string]$CmbTargetTab.SelectedItem.Content } else { "RUN" }
        Write-PendingImportToLua $script:CurrentLuaPath $TxtResult.Text $allChars $regionFilter $tTab
        Set-Status "Erfolgreich in AITodo.lua ($tTab) geschrieben! Beim naechsten Einloggen automatisch aktiv."
    } catch {
        Set-Status "Fehler beim Schreiben: $($_.Exception.Message)" $true
    }
})

# Async Gemini Call
$script:HttpClient = New-Object System.Net.Http.HttpClient
$script:HttpClient.Timeout = [TimeSpan]::FromSeconds(90)
$script:ActiveTask = $null

$script:PollTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:PollTimer.Interval = [TimeSpan]::FromMilliseconds(100)
$script:PollTimer.Add_Tick({
    if ($script:ActiveTask -and $script:ActiveTask.IsCompleted) {
        $script:PollTimer.Stop()
        $BtnAskGemini.IsEnabled = $true
        $BtnAskGemini.Content = "* Mit Gemini generieren"

        try {
            $resp = $script:ActiveTask.GetAwaiter().GetResult()
            $body = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            if (-not $resp.IsSuccessStatusCode) {
                Set-Status "Gemini API Fehler ($($resp.StatusCode)): $body" $true
                return
            }
            $json = $body | ConvertFrom-Json
            $text = $json.candidates[0].content.parts[0].text
            if ($text) {
                # Strip markdown code fences if Gemini wraps output in ```text ... ```
                $cleanText = ($text -replace '^```[a-zA-Z]*\r?\n', '' -replace '\r?\n```$', '').Trim()
                $TxtResult.Text = $cleanText
                Set-Status "Neue Aufgabenliste von Gemini erhalten! Jetzt kopieren oder in AITodo.lua schreiben."
            } else {
                Set-Status "Leere Antwort von Gemini erhalten." $true
            }
        } catch {
            Set-Status "Fehler bei Gemini-Antwort: $($_.Exception.Message)" $true
        } finally {
            $script:ActiveTask = $null
        }
    }
})

$BtnAskGemini.Add_Click({
    Save-CurrentConfig
    $apiKey = $PwdApiKey.Password.Trim()
    if (-not $apiKey) {
        Set-Status "Bitte zuerst deinen Gemini API-Key eintragen (oder 'Prompt kopieren' fuer Web-Chat nutzen)." $true
        return
    }

    $model = if ($CmbModel.SelectedItem) { [string]$CmbModel.SelectedItem.Content } else { "gemini-flash-latest" }
    $selected = Get-SelectedRunChars
    $tTab = if ($CmbTargetTab.SelectedItem) { [string]$CmbTargetTab.SelectedItem.Content } else { "RUN" }
    $fFocus = $CmbFactionFocus.Text
    $rStand = if ($CmbRepStanding.SelectedItem) { [string]$CmbRepStanding.SelectedItem.Content } else { "Auto (aus WoW)" }
    $fullPrompt = Build-FullPrompt $script:ParsedData $selected $TxtPrompt.Text $tTab $fFocus $rStand

    $payload = @{
        contents = @(
            @{
                parts = @(
                    @{ text = $fullPrompt }
                )
            }
        )
    } | ConvertTo-Json -Depth 6

    $uri = "https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent"
    $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, $uri)
    $req.Headers.Add("x-goog-api-key", $apiKey)
    $req.Content = New-Object System.Net.Http.StringContent($payload, [System.Text.Encoding]::UTF8, "application/json")

    $BtnAskGemini.IsEnabled = $false
    $BtnAskGemini.Content = "... Gemini denkt nach"
    Set-Status "Sende Anfrage an $model ..."

    $script:ActiveTask = $script:HttpClient.SendAsync($req)
    $script:PollTimer.Start()
})

$window.Add_Closing({
    Save-CurrentConfig
})

# Initial load
Refresh-Accounts
$window.ShowDialog() | Out-Null
