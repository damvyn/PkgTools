<#
    Pester 5+ tests for Format-StructuredText / Show-StructuredText.

    Run all:            Invoke-Pester .\Tests
    Offline only:       Invoke-Pester .\Tests -ExcludeTagFilter Web
    Web data only:      Invoke-Pester .\Tests -TagFilter Web

    The 'Web' tests download live JSON, XML, HTML and YAML and check that formatting keeps the data.
    A download that fails marks that case as skipped, not failed.
    The YAML data check needs the powershell-yaml module (Install-Module powershell-yaml);
    without it that check is skipped and a parser-free content check still runs.
#>

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\PkgTools.psd1') -Force -WarningAction SilentlyContinue

    function ConvertTo-Lf([string] $Text) { $Text -replace "`r`n", "`n" }

    # Sequence of tag names, to check HTML formatting keeps every element in order
    function Get-HtmlTagSequence([string] $Html) {
        ([regex]::Matches($Html, '</?[a-zA-Z][\w:.-]*') | ForEach-Object { $_.Value.ToLowerInvariant() }) -join ' '
    }

    # Visible text without any whitespace (formatting only moves whitespace around)
    function Get-HtmlTextContent([string] $Html) {
        $t = [regex]::Replace($Html, '(?is)<(script|style|pre|textarea)\b.*?</\1\s*>', '')
        [regex]::Replace([regex]::Replace($t, '<[^>]+>', ''), '\s+', '')
    }

    function Get-JsonData([string] $Json) {
        ConvertFrom-Json -InputObject $Json | ConvertTo-Json -Depth 100 -Compress
    }

    # XML infoset; line endings are normalized because the formatter writes LF
    function Get-XmlData([string] $Xml) {
        $doc = New-Object System.Xml.XmlDocument
        $doc.XmlResolver = $null
        $doc.LoadXml((ConvertTo-Lf $Xml.Trim()))
        $doc.OuterXml
    }

    # YAML lines with indentation and "- " spacing removed: formatting must not change these
    function Get-YamlContentLines([string] $Yaml) {
        @((ConvertTo-Lf $Yaml) -split "`n" |
            ForEach-Object {
                $l = ($_.Trim() -replace '^(-)\s+', '$1 ') -replace '^((?:- )+)-\s+', '$1- '
                $l -replace '([|>][+-]?)[1-9]([+-]?(?:\s+#.*)?)$', '$1$2'   # explicit indent indicator may change
            } |
            Where-Object { $_ -ne '' })
    }

    $script:HasYamlParser = [bool](Get-Command ConvertFrom-Yaml -ErrorAction SilentlyContinue)
    function Get-YamlData([string] $Yaml) {
        ConvertFrom-Yaml -Yaml $Yaml -AllDocuments | ConvertTo-Json -Depth 100 -Compress
    }
}

Describe 'Format-StructuredText' {

    Context 'Language detection' {
        It 'detects <Expected> for <Name>' -ForEach @(
            @{ Name = 'JSON object'; Text = '{"a":1}'; Expected = 'Json' }
            @{ Name = 'JSON array'; Text = '[1,2]'; Expected = 'Json' }
            @{ Name = 'JSON scalar'; Text = '42'; Expected = 'Json' }
            @{ Name = 'XML declaration'; Text = '<?xml version="1.0"?><r/>'; Expected = 'Xml' }
            @{ Name = 'XML element'; Text = '<config><item/></config>'; Expected = 'Xml' }
            @{ Name = 'HTML doctype'; Text = '<!DOCTYPE html><html><body></body></html>'; Expected = 'Html' }
            @{ Name = 'HTML fragment'; Text = '<div><p>x</p></div>'; Expected = 'Html' }
            @{ Name = 'malformed HTML'; Text = '<p>one<p>two<br>'; Expected = 'Html' }
            @{ Name = 'YAML mapping'; Text = "a: 1`nb: 2"; Expected = 'Yaml' }
            @{ Name = 'YAML sequence'; Text = "- a`n- b"; Expected = 'Yaml' }
            @{ Name = 'YAML document'; Text = "---`na: 1"; Expected = 'Yaml' }
            @{ Name = 'YAML after comment'; Text = "# c`nkey: v"; Expected = 'Yaml' }
        ) {
            (Format-StructuredText -InputObject $Text -Detailed).Language | Should -Be $Expected
        }

        It 'throws for invalid JSON' {
            { '{"a":' | Format-StructuredText } | Should -Throw '*not valid JSON*'
        }

        It 'throws for text it cannot recognize' {
            { 'just some words' | Format-StructuredText } | Should -Throw '*Could not detect*'
        }

        It 'throws for empty input' {
            { '   ' | Format-StructuredText } | Should -Throw '*No input*'
        }
    }

    Context 'JSON' {
        It 'indents and keeps values exactly as written' {
            $out = '{"n":1.50,"s":"a\u00e9\"b","e":[],"o":{},"l":[true,null]}' | Format-StructuredText
            $out | Should -Be (ConvertTo-Lf @'
{
  "n": 1.50,
  "s": "a\u00e9\"b",
  "e": [],
  "o": {},
  "l": [
    true,
    null
  ]
}
'@)
        }

        It 'honours -IndentSize and -UseTabs' {
            '{"a":[1]}' | Format-StructuredText -IndentSize 4 | Should -Be "{`n    `"a`": [`n        1`n    ]`n}"
            '{"a":1}' | Format-StructuredText -UseTabs | Should -Be "{`n`t`"a`": 1`n}"
        }

        It 'joins multi-line pipeline input' {
            @('{', '"a": 1', '}') | Format-StructuredText | Should -Be "{`n  `"a`": 1`n}"
        }
    }

    Context 'XML' {
        It 'keeps the declaration and its encoding' {
            $out = '<?xml version="1.0" encoding="windows-1252"?><r><a x="1">t</a><b/></r>' | Format-StructuredText
            $out | Should -Be "<?xml version=`"1.0`" encoding=`"windows-1252`"?>`n<r>`n  <a x=`"1`">t</a>`n  <b />`n</r>"
        }

        It 'does not add a declaration' {
            '<r><a/></r>' | Format-StructuredText | Should -Be "<r>`n  <a />`n</r>"
        }

        It 'does not resolve external entities' {
            $xxe = '<?xml version="1.0"?><!DOCTYPE r [<!ENTITY x SYSTEM "file:///c:/windows/win.ini">]><r>&x;</r>'
            $out = $xxe | Format-StructuredText -Language Xml
            $out | Should -Not -Match 'fonts|extensions'
        }
    }

    Context 'HTML' {
        It 'indents blocks and keeps inline elements on the text line' {
            '<div><p>Hello <b>world</b></p><ul><li>x</li></ul></div>' | Format-StructuredText |
                Should -Be "<div>`n  <p>Hello <b>world</b></p>`n  <ul>`n    <li>x</li>`n  </ul>`n</div>"
        }

        It 'keeps <pre> content untouched' {
            $out = "<div><pre>  a`n    b</pre></div>" | Format-StructuredText
            $out | Should -BeLike "*<pre>  a`n    b</pre>*"
        }

        It 're-indents script bodies' {
            $out = "<body><script>`n        var a = 1;`n          if (a) {}`n</script></body>" | Format-StructuredText
            $out | Should -Be "<body>`n  <script>`n    var a = 1;`n      if (a) {}`n  </script>`n</body>"
        }
    }

    Context 'YAML' {
        BeforeAll {
            $script:yaml = ConvertTo-Lf @'
# comment
root:
      name:    demo
      list:
      -   a
      -   b:  1
          c: 2
      -   - nested
          - nested2
      script: |
          echo "hi"
            indented

          done
      folded: >-
          one
          two
      explicit: |2
          two-space lead
      flow: {x: 1, y: [1,2]}
      # trailing comment
other: x
---
second: doc
'@
        }

        It 'normalizes indentation to 2 spaces' {
            $yaml | Format-StructuredText | Should -Be (ConvertTo-Lf @'
# comment
root:
  name:    demo
  list:
  - a
  - b:  1
    c: 2
  - - nested
    - nested2
  script: |
    echo "hi"
      indented

    done
  folded: >-
    one
    two
  explicit: |2
      two-space lead
  flow: {x: 1, y: [1,2]}
  # trailing comment
other: x
---
second: doc
'@)
        }

        It 'normalizes indentation to 4 spaces and updates explicit block indicators' {
            $out = $yaml | Format-StructuredText -IndentSize 4
            $out | Should -Match '(?m)^    name:    demo$'
            $out | Should -Match '(?m)^      c: 2$'
            $out | Should -Match '(?m)^        echo "hi"$'
            $out | Should -Match '(?m)^          indented$'
            $out | Should -Match '(?m)^    explicit: \|4$'
            $out | Should -Match '(?m)^          two-space lead$'
        }

        It 'is idempotent' {
            $once = $yaml | Format-StructuredText
            $once | Format-StructuredText | Should -Be $once
        }

        It 'keeps the content of every line' {
            Get-YamlContentLines ($yaml | Format-StructuredText -IndentSize 4) | Should -Be (Get-YamlContentLines $yaml)
        }

        It 'warns that tabs are not allowed and uses spaces' {
            $out = "a:`n    b: 1" | Format-StructuredText -UseTabs -WarningVariable w -WarningAction SilentlyContinue
            $w | Should -Not -BeNullOrEmpty
            $out | Should -Be "a:`n  b: 1"
        }

        It 'formats YAML flow syntax when -Language Yaml is given' {
            '{a: 1}' | Format-StructuredText -Language Yaml | Should -Be '{a: 1}'
        }
    }

    Context '-Path and -Detailed' {
        It 'reads a file with a BOM' {
            $file = Join-Path $TestDrive 'bom.json'
            [System.IO.File]::WriteAllText($file, '{"a":1}', (New-Object System.Text.UTF8Encoding($true)))
            $r = Format-StructuredText -Path $file -Detailed
            $r.Language | Should -Be 'Json'
            $r.Text | Should -Be "{`n  `"a`": 1`n}"
        }
    }
}

Describe 'Show-StructuredText' {
    It 'is available as the alias "formatted"' {
        (Get-Alias formatted).ResolvedCommandName | Should -Be 'Show-StructuredText'
    }

    It 'pages the formatted lines with Out-Host -Paging' {
        Mock -CommandName Out-Host -ModuleName PkgTools -MockWith { }
        '{"a":1}' | formatted
        # one call per piped line: '{', '  "a": 1', '}'
        Should -Invoke -CommandName Out-Host -ModuleName PkgTools -Times 3 -Exactly -ParameterFilter { $Paging }
    }

    It 'keeps non-ASCII text intact (no more.com code-page conversion)' {
        $script:shown = New-Object System.Collections.Generic.List[string]
        Mock -CommandName Out-Host -ModuleName PkgTools -MockWith { $script:shown.Add($InputObject) }
        $uk = [string]::new([char[]](0x0410, 0x043D, 0x0456, 0x043C, 0x0435, 0x0020, 0x0491, 0x0454, 0x0457))   # Ukrainian letters
        "<div><p>$uk</p></div>" | formatted
        ($script:shown -join "`n") | Should -BeLike "*$uk*"
    }

    It 'prints nothing more after the user quits paging with Q' {
        Mock -CommandName Out-Host -ModuleName PkgTools -ParameterFilter { $Paging } -MockWith { throw [System.Management.Automation.HaltCommandException]::new() }
        Mock -CommandName Out-Host -ModuleName PkgTools -ParameterFilter { -not $Paging } -MockWith { }
        { '{"a":1}' | formatted } | Should -Not -Throw
        Should -Invoke -CommandName Out-Host -ModuleName PkgTools -ParameterFilter { -not $Paging } -Times 0 -Exactly
    }

    It 'falls back to plain output when the host cannot page' {
        $script:shown = New-Object System.Collections.Generic.List[string]
        Mock -CommandName Out-Host -ModuleName PkgTools -ParameterFilter { $Paging } -MockWith { throw [System.NotImplementedException]::new('no paging') }
        Mock -CommandName Out-Host -ModuleName PkgTools -ParameterFilter { -not $Paging } -MockWith { $script:shown.Add($InputObject) }
        '{"a":1}' | formatted
        $script:shown | Should -Be @('{', '  "a": 1', '}')
    }
}

Describe 'Format-StructuredText with web data' -Tag 'Web' {
    BeforeDiscovery {
        $WebCases = @(
            @{ Name = 'GitHub repo API'; File = 'gh-repo.json'; Language = 'Json'; Url = 'https://api.github.com/repos/PowerShell/PowerShell' }
            @{ Name = 'GitHub releases API'; File = 'gh-releases.json'; Language = 'Json'; Url = 'https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=5' }
            @{ Name = 'JSONPlaceholder users'; File = 'users.json'; Language = 'Json'; Url = 'https://jsonplaceholder.typicode.com/users' }
            @{ Name = 'PowerShell blog RSS'; File = 'ps-blog-rss.xml'; Language = 'Xml'; Url = 'https://devblogs.microsoft.com/powershell/feed/' }
            @{ Name = 'PowerShell Gallery OData feed'; File = 'nuget-feed.xml'; Language = 'Xml'; Url = 'https://www.powershellgallery.com/api/v2/FindPackagesById()?id=%27Pester%27&$top=3' }
            @{ Name = 'example.com'; File = 'example.html'; Language = 'Html'; Url = 'https://example.com/' }
            @{ Name = 'python.org'; File = 'python-org.html'; Language = 'Html'; Url = 'https://www.python.org/' }
            @{ Name = 'Wikipedia article'; File = 'wiki-yaml.html'; Language = 'Html'; Url = 'https://en.wikipedia.org/wiki/YAML' }
            @{ Name = 'Ukrainian Wikipedia article'; File = 'uk-wiki-yaml.html'; Language = 'Html'; Url = 'https://uk.wikipedia.org/wiki/YAML' }
            @{ Name = 'Kubernetes deployment'; File = 'k8s-deployment.yaml'; Language = 'Yaml'; Url = 'https://raw.githubusercontent.com/kubernetes/website/main/content/en/examples/application/deployment.yaml' }
            @{ Name = 'OpenAPI petstore'; File = 'petstore.yaml'; Language = 'Yaml'; Url = 'https://raw.githubusercontent.com/OAI/OpenAPI-Specification/main/_archive_/schemas/v3.0/pass/petstore.yaml' }
            @{ Name = 'GitHub Actions workflow'; File = 'gh-workflow.yml'; Language = 'Yaml'; Url = 'https://raw.githubusercontent.com/actions/starter-workflows/main/ci/dotnet-desktop.yml' }
            @{ Name = 'Docker Compose file'; File = 'compose.yaml'; Language = 'Yaml'; Url = 'https://raw.githubusercontent.com/docker/awesome-compose/master/wordpress-mysql/compose.yaml' }
            @{ Name = 'Azure Pipelines definition'; File = 'azure-pipelines.yml'; Language = 'Yaml'; Url = 'https://raw.githubusercontent.com/ansible/ansible/devel/.azure-pipelines/azure-pipelines.yml' }
        )
    }

    Context '<Name>' -ForEach $WebCases {
        BeforeAll {
            $ProgressPreference = 'SilentlyContinue'
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $path = Join-Path $TestDrive $File
            $downloadError = $null
            try {
                Invoke-WebRequest -Uri $Url -OutFile $path -UseBasicParsing -TimeoutSec 60 `
                    -Headers @{ 'User-Agent' = 'PkgTools-Pester' } -ErrorAction Stop
            }
            catch { $downloadError = $_.Exception.Message }

            if (-not $downloadError) {
                $raw = [System.IO.File]::ReadAllText($path)
                $sw = [System.Diagnostics.Stopwatch]::StartNew()
                $result = Format-StructuredText -Path $path -Detailed -WarningAction SilentlyContinue
                $elapsed = $sw.Elapsed
            }
        }

        BeforeEach {
            if ($downloadError) { Set-ItResult -Skipped -Because "download failed: $downloadError" }
        }

        It 'is detected as <Language>' {
            $result.Language | Should -Be $Language
        }

        It 'formats in under 15 seconds' {
            $elapsed.TotalSeconds | Should -BeLessThan 15
        }

        It 'is idempotent' {
            $result.Text | Format-StructuredText -Language $Language | Should -Be $result.Text
        }

        It 'keeps the data' {
            switch ($Language) {
                'Json' { Get-JsonData $result.Text | Should -Be (Get-JsonData $raw) }
                'Xml' { Get-XmlData $result.Text | Should -Be (Get-XmlData $raw) }
                'Html' {
                    Get-HtmlTagSequence $result.Text | Should -Be (Get-HtmlTagSequence $raw)
                    Get-HtmlTextContent $result.Text | Should -Be (Get-HtmlTextContent $raw)
                }
                'Yaml' { Get-YamlContentLines $result.Text | Should -Be (Get-YamlContentLines $raw) }
            }
        }

        It 'keeps the YAML data at indent 2 and 4' -Skip:($Language -ne 'Yaml') {
            if (-not $HasYamlParser) { Set-ItResult -Skipped -Because 'the powershell-yaml module is not installed' }
            $expected = Get-YamlData $raw
            Get-YamlData $result.Text | Should -Be $expected
            Get-YamlData (Format-StructuredText -Path $path -IndentSize 4) | Should -Be $expected
        }
    }
}
