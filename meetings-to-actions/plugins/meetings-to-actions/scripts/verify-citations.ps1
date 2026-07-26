# CONTRACT: references/verification-contract.md v1 - behaviour is specified
# there, not here. Any change must land in three files: the contract, this
# script and verify-citations.sh, plus fixtures/expected.txt.
#
# Targets Windows PowerShell 5.1: no ternary, no ??, no -AsHashtable.
# Speaker comparisons use -ceq/-cmatch on purpose; the default operators are
# case-insensitive and would let "bruno" satisfy "Bruno".
#
# This file must stay pure ASCII. PowerShell 5.1 reads a BOM-less .ps1 as ANSI,
# so a UTF-8 em-dash arrives as three cp1252 characters, the last of which is a
# smart closing quote that terminates the enclosing string and cascades into
# dozens of bogus parse errors far from the real line.

$ErrorActionPreference = 'Stop'

# Emit UTF-8 without a BOM so non-ASCII document content (a speaker named
# "Jose'" with an accent, say) reaches stdout as the same bytes bash writes.
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$CONTRACT_VERSION = 1
$SCRIPT_VERSION   = '1.0.0'
$IMPL             = 'powershell'
$INV              = [System.Globalization.CultureInfo]::InvariantCulture

function Fail-Usage([string]$msg) {
  [Console]::Error.Write("verify-citations: $msg`n")
  exit 2
}

# ------------------------------------------------------------------ defaults
$Transcript      = ''
$DocsArg         = ''
$RootArg         = '.'
$Only            = 'citations,paths,links,stats'
$Format          = 'text'
$Strict          = $false
$AllowMissing    = ''
$Ignore          = 'node_modules/**,dist/**,build/**,coverage/**,.venv/**,.git/**'
$SpeakerPattern  = '^\[(\d{2}:\d{2})\]\s+([^:]+):'
$SelfTest        = $false
$BannerRoot      = ''

foreach ($a in $args) {
  $s = [string]$a
  if     ($s -like '--transcript=*')      { $Transcript     = $s.Substring(13) }
  elseif ($s -like '--docs=*')            { $DocsArg        = $s.Substring(7) }
  elseif ($s -like '--root=*')            { $RootArg        = $s.Substring(7) }
  elseif ($s -like '--only=*')            { $Only           = $s.Substring(7) }
  elseif ($s -like '--format=*')          { $Format         = $s.Substring(9) }
  elseif ($s -eq   '--strict')            { $Strict         = $true }
  elseif ($s -like '--allow-missing=*')   { $AllowMissing   = $s.Substring(16) }
  elseif ($s -like '--ignore=*')          { $Ignore         = $s.Substring(9) }
  elseif ($s -like '--speaker-pattern=*') { $SpeakerPattern = $s.Substring(18) }
  elseif ($s -eq   '--selftest')          { $SelfTest       = $true }
  elseif ($s -eq   '--version') {
    [Console]::Out.Write("verify-citations $SCRIPT_VERSION (contract v$CONTRACT_VERSION) [$IMPL]`n")
    exit 0
  }
  elseif ($s -eq '-h' -or $s -eq '--help') {
    [Console]::Out.Write("verify-citations $SCRIPT_VERSION (contract v$CONTRACT_VERSION) [$IMPL]`nSee references/verification-contract.md for the full specification.`n")
    exit 0
  }
  else { Fail-Usage "unknown flag: $s" }
}

if ($Format -ne 'text' -and $Format -ne 'json') { Fail-Usage "unknown format: $Format" }

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

if ($SelfTest) {
  $FixDir = Join-Path $ScriptDir 'fixtures'
  if (-not (Test-Path -LiteralPath $FixDir -PathType Container)) { Fail-Usage "fixtures directory not found: $FixDir" }
  $Transcript   = Join-Path $FixDir 'transcript.md'
  $DocsArg      = ((Join-Path $FixDir 'doc.md') + ',' + (Join-Path $FixDir 'other.md') + ',' + (Join-Path $FixDir 'tracker.md'))
  $RootArg      = $FixDir
  $Only         = 'citations,paths,links,stats'
  $Format       = 'text'
  $Strict       = $false
  $AllowMissing = ''
  $BannerRoot   = '<fixtures>'
}

if ($DocsArg    -eq '') { Fail-Usage '--docs is required' }
if ($Transcript -eq '') { Fail-Usage '--transcript is required' }
if (-not (Test-Path -LiteralPath $Transcript -PathType Leaf)) { Fail-Usage "cannot read transcript: $Transcript" }
if (-not (Test-Path -LiteralPath $RootArg -PathType Container)) { Fail-Usage "root is not a directory: $RootArg" }

$RootAbs = (Resolve-Path -LiteralPath $RootArg).Path
$RootAbs = $RootAbs.Replace('\', '/').TrimEnd('/')
if ($BannerRoot -eq '') { $BannerRoot = $RootArg }

$CheckOrder = @('citations', 'paths', 'links', 'stats')
$OnlyList   = @()
foreach ($c in $Only.Split(',')) {
  $c = $c.Trim()
  if ($c -eq '') { continue }
  if ($CheckOrder -notcontains $c) { Fail-Usage "unknown check: $c" }
  $OnlyList += $c
}
function Want([string]$c) { return ($OnlyList -contains $c) }

# ------------------------------------------------------------------ helpers

function Get-DisplayPath([string]$p) {
  # Display form: forward slashes, no leading "./", RootAbs prefix stripped.
  # Never absolutize first - see the note in verify-citations.sh.
  $q = $p.Replace('\', '/')
  if ($q.StartsWith($RootAbs + '/')) { $q = $q.Substring($RootAbs.Length + 1) }
  if ($q.StartsWith('./')) { $q = $q.Substring(2) }
  return $q
}

$IgnoreGlobs = @()
foreach ($g in $Ignore.Split(',')) { if ($g.Trim() -ne '') { $IgnoreGlobs += $g.Trim() } }

function Matches-AnyGlob([string]$tok, [string[]]$globs) {
  foreach ($g in $globs) { if ($tok -clike $g) { return $true } }
  return $false
}

$MimeTops = @('application','text','image','audio','video','multipart','font','model','message')

$ReCitation      = [regex]"\[(\d{2}:\d{2})\](?:\s+([A-Z][A-Za-z'-]*))?"
$ReLink          = [regex]"\]\(([^)]+)\)"
$ReExt           = [regex]"\.[A-Za-z0-9]{1,8}$"
$ReMime          = [regex]"^([a-z]+)/[^/]+$"
$ReRowId         = [regex]"^[A-Z][A-Za-z0-9]*-[A-Za-z0-9-]*$"
$ReTotal         = [regex]"\|\s*Total rows\s*\|\s*(\d+)"
$ReTranscriptPct = [regex]"\|\s*Rows with .Source = TRANSCRIPT.\s*\|\s*(\d+)\s*\(([\d.]+)%"
$ReCode          = [regex]"\|\s*Rows with .Source = CODE.\s*\|\s*(\d+)"
$ReCoverage      = [regex]"^\*\*Coverage:\*\*\s+(\d+)\s+rows"
$ReSpeaker       = [regex]$SpeakerPattern

function Get-Regions([string]$line, [bool]$fenced) {
  if ($fenced) { return @($line) }
  $out  = New-Object System.Collections.Generic.List[string]
  $rest = $line
  # Each iteration consumes at least one backtick, so this always terminates.
  while ($true) {
    $i = $rest.IndexOf('`')
    if ($i -lt 0) { break }
    $rest = $rest.Substring($i + 1)
    $j = $rest.IndexOf('`')
    if ($j -lt 0) { break }          # unbalanced backtick: stop
    $out.Add($rest.Substring(0, $j))
    $rest = $rest.Substring($j + 1)
  }
  return $out.ToArray()
}

function Strip-Token([string]$t) {
  foreach ($suffix in @(',', ';')) { if ($t.EndsWith($suffix)) { $t = $t.Substring(0, $t.Length - 1) } }
  if ($t.EndsWith('.')) { $t = $t.Substring(0, $t.Length - 1) }
  if ($t.StartsWith('(')) { $t = $t.Substring(1) }
  if ($t.EndsWith(')'))   { $t = $t.Substring(0, $t.Length - 1) }
  if ($t.StartsWith('[')) { $t = $t.Substring(1) }
  if ($t.EndsWith(']'))   { $t = $t.Substring(0, $t.Length - 1) }
  if ($t.StartsWith('{')) { $t = $t.Substring(1) }
  if ($t.EndsWith('}'))   { $t = $t.Substring(0, $t.Length - 1) }
  if ($t.StartsWith('"')) { $t = $t.Substring(1) }
  if ($t.EndsWith('"'))   { $t = $t.Substring(0, $t.Length - 1) }
  if ($t.StartsWith("'")) { $t = $t.Substring(1) }
  if ($t.EndsWith("'"))   { $t = $t.Substring(0, $t.Length - 1) }
  if ($t.EndsWith(':'))   { $t = $t.Substring(0, $t.Length - 1) }
  return $t
}

function Is-CandidatePath([string]$tok) {
  if (-not $tok.Contains('/')) { return $false }
  if ((-not $ReExt.IsMatch($tok)) -and (-not $tok.EndsWith('/'))) { return $false }
  if ($tok.Contains('://'))  { return $false }
  if ($tok.StartsWith('/'))  { return $false }
  foreach ($ch in @('<', '>', '{', '}', '*', '$', '|', '\')) { if ($tok.Contains($ch)) { return $false } }
  if ($tok.Contains('/:'))   { return $false }
  $m = $ReMime.Match($tok)
  if ($m.Success -and ($MimeTops -contains $m.Groups[1].Value)) { return $false }
  if (Matches-AnyGlob $tok $IgnoreGlobs) { return $false }
  return $true
}

function Read-Lines([string]$path) {
  $raw = [System.IO.File]::ReadAllLines($path)
  for ($i = 0; $i -lt $raw.Length; $i++) { $raw[$i] = $raw[$i].TrimEnd([char]13) }
  return $raw
}

function Path-Resolves([string]$rootAbs, [string]$docDir, [string]$tok) {
  if (Test-Path -LiteralPath ($rootAbs + '/' + $tok)) { return $true }
  if (Test-Path -LiteralPath ($docDir + '/' + $tok)) { return $true }
  return $false
}

# ------------------------------------------------------- transcript indexing
#
# These MUST be ordinal hashtables. PowerShell's @{} literal builds a
# case-INSENSITIVE table, so a document citing "[10:00] BRUNO" would find the
# key "10:00|Bruno" and the fabricated-attribution check would silently pass -
# the exact defect this script exists to catch. Using -ceq elsewhere does not
# help, because the lookup here is a key hit, not a comparison.
$TURNS       = New-Object System.Collections.Hashtable([System.StringComparer]::Ordinal)
$SPEAKERS_AT = New-Object System.Collections.Hashtable([System.StringComparer]::Ordinal)
$TurnCount   = 0

foreach ($line in (Read-Lines $Transcript)) {
  $m = $ReSpeaker.Match($line)
  if (-not $m.Success) { continue }
  $ts  = $m.Groups[1].Value
  $spk = $m.Groups[2].Value.Trim()
  $TURNS[($ts + '|' + $spk)] = $true
  $TurnCount++
  if (-not $SPEAKERS_AT.ContainsKey($ts)) {
    $SPEAKERS_AT[$ts] = @($spk)
  } elseif (-not ($SPEAKERS_AT[$ts] -ccontains $spk)) {
    $SPEAKERS_AT[$ts] = $SPEAKERS_AT[$ts] + $spk
  }
}

if ($TurnCount -eq 0) {
  Fail-Usage "no speaker turns indexed in $Transcript - check the transcript format or pass --speaker-pattern"
}

$SpeakerSet = New-Object System.Collections.Hashtable([System.StringComparer]::Ordinal)
foreach ($k in $TURNS.Keys) { $SpeakerSet[$k.Substring($k.IndexOf('|') + 1)] = $true }
$SpeakerCount = $SpeakerSet.Count

# ------------------------------------------------------------ document list
$Docs = New-Object System.Collections.Generic.List[string]
foreach ($entry in $DocsArg.Split(',')) {
  $e = $entry.Trim()
  if ($e -eq '') { continue }
  if (Test-Path -LiteralPath $e -PathType Container) {
    $found = New-Object System.Collections.Generic.List[string]
    $base  = $e.Replace('\', '/').TrimEnd('/')
    foreach ($f in (Get-ChildItem -LiteralPath $e -Recurse -File -Filter '*.md')) {
      $full = $f.FullName.Replace('\', '/')
      $baseFull = (Resolve-Path -LiteralPath $e).Path.Replace('\', '/').TrimEnd('/')
      $found.Add($base + '/' + $full.Substring($baseFull.Length + 1))
    }
    $arr = $found.ToArray()
    [Array]::Sort($arr, [StringComparer]::Ordinal)
    foreach ($f in $arr) { $Docs.Add($f) }
  }
  elseif (Test-Path -LiteralPath $e -PathType Leaf) { $Docs.Add($e) }
  elseif (Test-Path -LiteralPath ($RootArg + '/' + $e) -PathType Leaf) { $Docs.Add($RootArg + '/' + $e) }
  else { Fail-Usage "docs entry not found: $e" }
}
if ($Docs.Count -eq 0) { Fail-Usage '--docs matched no files' }

# ------------------------------------- pass 1: run-scoped new-file registry
$DeclaredNew = New-Object System.Collections.Hashtable([System.StringComparer]::Ordinal)
foreach ($doc in $Docs) {
  $p1DocDir = (Resolve-Path -LiteralPath (Split-Path -Parent (Resolve-Path -LiteralPath $doc).Path)).Path.Replace('\', '/').TrimEnd('/')
  $fenced = $false
  foreach ($line in (Read-Lines $doc)) {
    $trimmed = $line.TrimStart()
    if ($trimmed.StartsWith('```')) { $fenced = -not $fenced; continue }
    $lower = $line.ToLowerInvariant()
    if (-not ($lower.Contains('(new)') -or $lower.Contains('<!-- verify:new -->'))) { continue }
    foreach ($raw in (Get-Regions $line $fenced)) {
      foreach ($piece in $raw.Split(@(' ', "`t"), [System.StringSplitOptions]::RemoveEmptyEntries)) {
        $tok = Strip-Token $piece
        if (-not (Is-CandidatePath $tok)) { continue }
        # A path that already resolves needs no exemption.
        if (Path-Resolves $RootAbs $p1DocDir $tok) { continue }
        $DeclaredNew[$tok] = $true
      }
    }
  }
}
foreach ($g in $AllowMissing.Split(',')) { if ($g.Trim() -ne '') { $DeclaredNew[$g.Trim()] = $true } }

function DeclaredNew-Covers([string]$tok) {
  if ($DeclaredNew.ContainsKey($tok)) { return $true }
  foreach ($key in $DeclaredNew.Keys) {
    if ($key.EndsWith('/')) {
      if ($tok.StartsWith($key)) { return $true }
    } elseif ($tok -clike $key) { return $true }
  }
  return $false
}

# --------------------------------------------------------- pass 2: analysis
$Findings = New-Object System.Collections.Generic.List[string]
$Checked  = @{}; $Failed = @{}; $Warned = @{}
foreach ($c in $CheckOrder) { $Checked[$c] = 0; $Failed[$c] = 0; $Warned[$c] = 0 }
$CheckIndex = @{ 'citations' = 1; 'paths' = 2; 'links' = 3; 'stats' = 4 }

function Add-Finding([string]$sev, [string]$check, [string]$doc, [int]$ln, [string]$subject, [string]$detail) {
  $idx = $CheckIndex[$check]
  $rec = "$idx`t$doc`t" + $ln.ToString('00000000', $INV) + "`t$subject`t$sev`t$detail"
  $Findings.Add($rec)
  if ($sev -eq 'FAIL') { $Failed[$check] = $Failed[$check] + 1 } else { $Warned[$check] = $Warned[$check] + 1 }
}

$StatSkipped = 0

foreach ($doc in $Docs) {
  $docrel = Get-DisplayPath $doc
  $docdir = (Resolve-Path -LiteralPath (Split-Path -Parent (Resolve-Path -LiteralPath $doc).Path)).Path.Replace('\', '/').TrimEnd('/')
  $fenced = $false
  $lineno = 0
  $drTotal = 0; $drTranscript = 0; $drCode = 0
  $statClaims = New-Object System.Collections.Generic.List[object]

  foreach ($line in (Read-Lines $doc)) {
    $lineno++
    $trimmed = $line.TrimStart()
    if ($trimmed.StartsWith('```')) { $fenced = -not $fenced; continue }

    # ---- citations
    if (Want 'citations') {
      foreach ($m in $ReCitation.Matches($line)) {
        $ts   = $m.Groups[1].Value
        $name = $m.Groups[2].Value
        $Checked['citations'] = $Checked['citations'] + 1
        if ($name -eq '') {
          Add-Finding 'WARN' 'citations' $docrel $lineno "[$ts]" 'bare timestamp, no speaker'
        } elseif ($TURNS.ContainsKey($ts + '|' + $name)) {
          # exact, case-sensitive hit
        } elseif ($SPEAKERS_AT.ContainsKey($ts)) {
          Add-Finding 'FAIL' 'citations' $docrel $lineno "[$ts] $name" ("spoke at " + $ts + ": " + ($SPEAKERS_AT[$ts] -join ', '))
        } else {
          Add-Finding 'FAIL' 'citations' $docrel $lineno "[$ts] $name" "no turn at $ts"
        }
      }
    }

    # ---- paths
    if (Want 'paths') {
      foreach ($raw in (Get-Regions $line $fenced)) {
        foreach ($piece in $raw.Split(@(' ', "`t"), [System.StringSplitOptions]::RemoveEmptyEntries)) {
          $tok = Strip-Token $piece
          if (-not (Is-CandidatePath $tok)) { continue }
          $Checked['paths'] = $Checked['paths'] + 1
          if (Path-Resolves $RootAbs $docdir $tok) { continue }
          if (DeclaredNew-Covers $tok) { continue }
          Add-Finding 'FAIL' 'paths' $docrel $lineno $tok 'not found under root or alongside doc'
        }
      }
    }

    # ---- links
    # Skipped inside a fence: a "](" sequence in a code block is example text,
    # not a link. Documentation quoting a regex would otherwise report itself.
    if ((Want 'links') -and (-not $fenced)) {
      foreach ($m in $ReLink.Matches($line)) {
        $target = $m.Groups[1].Value
        $sp = $target.IndexOf(' "')
        if ($sp -ge 0) { $target = $target.Substring(0, $sp) }
        $hash = $target.IndexOf('#')
        if ($hash -ge 0) { $target = $target.Substring(0, $hash) }
        if ($target -eq '') { continue }
        if ($target.StartsWith('http://') -or $target.StartsWith('https://') -or
            $target.StartsWith('mailto:') -or $target.Contains('://')) { continue }
        # placeholder targets in document templates
        $isPlaceholder = $false
        foreach ($ch in @('{', '}', '<', '>', '...')) { if ($target.Contains($ch)) { $isPlaceholder = $true } }
        if ($isPlaceholder) { continue }
        $Checked['links'] = $Checked['links'] + 1
        if (-not (Test-Path -LiteralPath ($docdir + '/' + $target))) {
          Add-Finding 'FAIL' 'links' $docrel $lineno $target 'target does not resolve'
        }
      }
    }

    # ---- stats: accumulate row counts and stash self-claims
    if (Want 'stats') {
      if ($line.StartsWith('|')) {
        $cells = $line.Split('|')
        $first = ''
        if ($cells.Length -gt 1) { $first = $cells[1].Trim() }
        if ($ReRowId.IsMatch($first)) {
          $drTotal++
          foreach ($cell in $cells) {
            $v = $cell.Trim()
            if ($v -ceq 'TRANSCRIPT') { $drTranscript++ }
            elseif ($v -ceq 'CODE')   { $drCode++ }
          }
        }
      }
      $mt = $ReTotal.Match($line)
      $mp = $ReTranscriptPct.Match($line)
      $mc = $ReCode.Match($line)
      $mv = $ReCoverage.Match($line)
      if ($mt.Success) {
        $statClaims.Add(@{ line = $lineno; label = 'Total rows'; value = [int]$mt.Groups[1].Value; pct = '' })
      } elseif ($mp.Success) {
        $statClaims.Add(@{ line = $lineno; label = 'Rows with TRANSCRIPT'; value = [int]$mp.Groups[1].Value; pct = $mp.Groups[2].Value })
      } elseif ($mc.Success) {
        $statClaims.Add(@{ line = $lineno; label = 'Rows with CODE'; value = [int]$mc.Groups[1].Value; pct = '' })
      } elseif ($mv.Success) {
        $statClaims.Add(@{ line = $lineno; label = 'Coverage'; value = [int]$mv.Groups[1].Value; pct = '' })
      }
    }
  }

  # ---- stats: compare stashed claims against the recount
  if (Want 'stats') {
    if ($statClaims.Count -eq 0) {
      $StatSkipped++
    } else {
      foreach ($claim in $statClaims) {
        $Checked['stats'] = $Checked['stats'] + 1
        $actual = $null
        switch ($claim.label) {
          'Total rows'           { $actual = $drTotal }
          'Coverage'             { $actual = $drTotal }
          'Rows with TRANSCRIPT' { $actual = $drTranscript }
          'Rows with CODE'       { $actual = $drCode }
        }
        if ($null -eq $actual) {
          Add-Finding 'WARN' 'stats' $docrel $claim.line $claim.label 'cannot be recounted'
          continue
        }
        if ($claim.value -ne $actual) {
          Add-Finding 'FAIL' 'stats' $docrel $claim.line $claim.label ("declared " + $claim.value + ", actual " + $actual)
          continue
        }
        if ($claim.pct -ne '' -and $drTotal -gt 0) {
          $declared = [double]::Parse($claim.pct, $INV)
          $real     = 100.0 * $actual / $drTotal
          if ([math]::Abs($real - $declared) -gt 0.1) {
            $realStr = [math]::Round($real, 1, [System.MidpointRounding]::AwayFromZero).ToString('0.0', $INV)
            Add-Finding 'FAIL' 'stats' $docrel $claim.line $claim.label ("declared " + $claim.pct + "%, actual " + $realStr + "%")
          }
        }
      }
    }
  }
}

# ------------------------------------------------------------------- output
$TotalFail = 0; $TotalWarn = 0
foreach ($c in $CheckOrder) { $TotalFail += $Failed[$c]; $TotalWarn += $Warned[$c] }
if ($TotalFail -gt 0) { $Result = 'FAIL' } else { $Result = 'PASS' }

$SortedFindings = $Findings.ToArray()
# Ordinal sort over the whole record reproduces GNU `LC_ALL=C sort -k1,1n
# -k2,2 -k3,3n -k4,4` exactly, because field 1 is a single digit and field 3 is
# zero-padded to a fixed width, so byte order and numeric order coincide.
[Array]::Sort($SortedFindings, [StringComparer]::Ordinal)

$DeclaredArr = @()
foreach ($k in $DeclaredNew.Keys) { $DeclaredArr += $k }
[Array]::Sort($DeclaredArr, [StringComparer]::Ordinal)

$out = New-Object System.Collections.Generic.List[string]

if ($Format -eq 'json') {
  function Esc([string]$v) { return $v.Replace('\', '\\').Replace('"', '\"') }
  $out.Add('{')
  $out.Add('  "version": "' + $SCRIPT_VERSION + '",')
  $out.Add('  "contract": ' + $CONTRACT_VERSION + ',')
  $out.Add('  "root": "' + (Esc $BannerRoot) + '",')
  $out.Add('  "transcript": { "path": "' + (Esc (Get-DisplayPath $Transcript)) + '", "speakers": ' + $SpeakerCount + ', "turns": ' + $TurnCount + ' },')
  $sumLines = New-Object System.Collections.Generic.List[string]
  foreach ($c in $CheckOrder) {
    if (-not (Want $c)) { continue }
    $sumLines.Add('    "' + $c + '": { "checked": ' + $Checked[$c] + ', "fail": ' + $Failed[$c] + ', "warn": ' + $Warned[$c] + ' }')
  }
  $out.Add('  "summary": {')
  for ($i = 0; $i -lt $sumLines.Count; $i++) {
    if ($i -lt $sumLines.Count - 1) { $out.Add($sumLines[$i] + ',') } else { $out.Add($sumLines[$i]) }
  }
  $out.Add('  },')
  $dq = @()
  foreach ($d in $DeclaredArr) { $dq += ('"' + (Esc $d) + '"') }
  $out.Add('  "declaredNew": [' + ($dq -join ', ') + '],')
  $out.Add('  "result": "' + $Result + '",')
  if ($SortedFindings.Count -eq 0) {
    $out.Add('  "findings": []')
  } else {
    $out.Add('  "findings": [')
    for ($i = 0; $i -lt $SortedFindings.Count; $i++) {
      $f = $SortedFindings[$i].Split("`t")
      $name = $CheckOrder[[int]$f[0] - 1]
      $row = '    { "check": "' + $name + '", "severity": "' + $f[4] + '", "doc": "' + (Esc $f[1]) +
             '", "line": ' + [int]$f[2] + ', "subject": "' + (Esc $f[3]) + '", "detail": "' + (Esc $f[5]) + '" }'
      if ($i -lt $SortedFindings.Count - 1) { $out.Add($row + ',') } else { $out.Add($row) }
    }
    $out.Add('  ]')
  }
  $out.Add('}')
} else {
  $out.Add("verify-citations $SCRIPT_VERSION (contract v$CONTRACT_VERSION) [$IMPL]")
  $out.Add('transcript: ' + (Get-DisplayPath $Transcript) + '  (' + $SpeakerCount + ' speakers, ' + $TurnCount + ' turns)')
  $out.Add('root:       ' + $BannerRoot)
  $out.Add('docs:       ' + $Docs.Count + ' file(s)')
  $out.Add('checks:     ' + ($OnlyList -join ', '))

  if ($SortedFindings.Count -gt 0) {
    $out.Add('')
    foreach ($rec in $SortedFindings) {
      $f = $rec.Split("`t")
      $name = $CheckOrder[[int]$f[0] - 1]
      $loc  = $f[1] + ':' + [int]$f[2]
      $out.Add($f[4].PadRight(4) + '  ' + $name.PadRight(9) + '  ' + $loc.PadRight(24) + '  ' + $f[3].PadRight(17) + '  ' + $f[5])
    }
  }

  $out.Add('')
  $out.Add('check'.PadRight(10) + ' ' + 'checked'.PadLeft(7) + ' ' + 'fail'.PadLeft(5) + ' ' + 'warn'.PadLeft(5))
  foreach ($c in $CheckOrder) {
    if (-not (Want $c)) { continue }
    $out.Add($c.PadRight(10) + ' ' + ([string]$Checked[$c]).PadLeft(7) + ' ' + ([string]$Failed[$c]).PadLeft(5) + ' ' + ([string]$Warned[$c]).PadLeft(5))
  }

  $out.Add('')
  if ($DeclaredArr.Count -gt 0) {
    $out.Add('new-file declarations: ' + $DeclaredArr.Count + '  (' + ($DeclaredArr -join ', ') + ')')
  } else {
    $out.Add('new-file declarations: 0')
  }
  if ((Want 'stats') -and $StatSkipped -gt 0) {
    $out.Add('stats: SKIP on ' + $StatSkipped + ' document(s) with no self-reported count')
  }
  $out.Add('RESULT: ' + $Result + '  (' + $TotalFail + ' failure(s), ' + $TotalWarn + ' warning(s))')
}

$Rendered = ($out -join "`n")

if ($SelfTest) {
  $expectedPath = Join-Path (Join-Path $ScriptDir 'fixtures') 'expected.txt'
  if (-not (Test-Path -LiteralPath $expectedPath -PathType Leaf)) {
    [Console]::Error.Write("verify-citations: selftest oracle missing: $expectedPath`n")
    exit 2
  }
  # The oracle carries "[IMPL]" where the banner names the implementation, so
  # one expected.txt serves both scripts.
  $expected = ((Read-Lines $expectedPath) -join "`n").Replace('[IMPL]', "[$IMPL]")
  if ($expected.TrimEnd("`n") -ceq $Rendered.TrimEnd("`n")) {
    [Console]::Out.Write("SELFTEST OK - verify-citations $SCRIPT_VERSION (contract v$CONTRACT_VERSION) [$IMPL]`n")
    exit 0
  }
  [Console]::Out.Write("SELFTEST FAILED - output differs from fixtures/expected.txt`n`n")
  $exp = $expected.TrimEnd("`n").Split("`n")
  $got = $Rendered.TrimEnd("`n").Split("`n")
  $max = [math]::Max($exp.Length, $got.Length)
  for ($i = 0; $i -lt $max; $i++) {
    $e = ''; $g = ''
    if ($i -lt $exp.Length) { $e = $exp[$i] }
    if ($i -lt $got.Length) { $g = $got[$i] }
    if (-not ($e -ceq $g)) {
      [Console]::Out.Write("line $($i + 1):`n  expected: $e`n  actual:   $g`n")
    }
  }
  exit 1
}

[Console]::Out.Write($Rendered + "`n")

if ($TotalFail -gt 0) { exit 1 }
if ($Strict -and $TotalWarn -gt 0) { exit 3 }
exit 0
