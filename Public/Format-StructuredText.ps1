function Format-StructuredText {
	<#
.SYNOPSIS
    Pretty-prints JSON, XML, HTML or YAML text. The input language is detected automatically.

.DESCRIPTION
    Reads text from the pipeline, from -InputObject or from a file (-Path), works out whether
    it is JSON, XML, HTML or YAML, and returns the text re-indented.

      JSON  Re-indented token by token, so numbers, dates, key order and escapes are kept
            exactly as written. The input is validated with ConvertFrom-Json first.
      XML   Parsed with System.Xml and written back with indentation. The XML declaration is
            kept only if the input had one. External DTDs/entities are never fetched.
      HTML  Formatted by a forgiving tokenizer (HTML is rarely valid XML). Block elements go
            on their own lines and are indented; inline elements (a, span, b, em, ...) stay
            within the text line; void elements (br, img, meta, ...) don't indent; the contents
            of <pre> and <textarea> are left untouched; <script>/<style> bodies are re-indented.
      YAML  Block structure re-indented to -IndentSize spaces; comments, quoting, tags, anchors,
            document markers and block scalars (| and >) are kept as written. YAML does not
            allow tabs, so -UseTabs is ignored for YAML. If the powershell-yaml module is
            installed, the input is validated and the result is checked to parse to the same data.

    YAML is a superset of JSON: text starting with { or [ is treated as JSON. Use -Language Yaml
    to format YAML whose first line is a flow collection.

    Works in Windows PowerShell 5.1 and PowerShell 7+.

.PARAMETER InputObject
    The text to format. Accepts pipeline input; multiple lines (e.g. from Get-Content) are joined.

.PARAMETER Path
    A file to read instead of InputObject.

.PARAMETER Language
    Auto (default), Json, Xml, Html or Yaml. Use to override detection.

.PARAMETER IndentSize
    Spaces per indent level (default 2). Ignored if -UseTabs is set (except for YAML).

.PARAMETER UseTabs
    Indent with tabs instead of spaces.

.PARAMETER Detailed
    Return an object with Language and Text properties instead of just the formatted string.

.EXAMPLE
    Invoke-RestMethod ... | ConvertTo-Json -Compress | Format-StructuredText

.EXAMPLE
    Format-StructuredText -Path .\response.xml -IndentSize 4

.EXAMPLE
    Get-Content .\page.html -Raw | Format-StructuredText -Detailed

.EXAMPLE
    Get-Content .\pipeline.yml | Format-StructuredText -IndentSize 4

.EXAMPLE
    '{"a":1,"b":[true,null]}' | Format-StructuredText

.EXAMPLE
    (Invoke-WebRequest https://example.com).Content | formatted
    Same result shown page by page (see Show-StructuredText).
#>
	[CmdletBinding(DefaultParameterSetName = 'Text')]
	[OutputType([string])]
	param(
		[Parameter(ParameterSetName = 'Text', Position = 0, ValueFromPipeline = $true)]
		[AllowEmptyString()]
		[AllowNull()]
		[string[]] $InputObject,

		[Parameter(ParameterSetName = 'File', Mandatory = $true)]
		[string] $Path,

		[ValidateSet('Auto', 'Json', 'Xml', 'Html', 'Yaml')]
		[string] $Language = 'Auto',

		[ValidateRange(1, 16)]
		[int] $IndentSize = 2,

		[switch] $UseTabs,

		[switch] $Detailed
	)

	begin {
		Set-StrictMode -Version 2
		$collected = New-Object System.Collections.Generic.List[string]
		$indentUnit = if ($UseTabs) { "`t" } else { ' ' * $IndentSize }
	}

	process {
		if ($PSCmdlet.ParameterSetName -eq 'Text' -and $null -ne $InputObject) {
			foreach ($s in $InputObject) { $collected.Add($s) }
		}
	}

	end {
		if ($PSCmdlet.ParameterSetName -eq 'File') {
			$resolved = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
			$text = [System.IO.File]::ReadAllText($resolved)
		}
		else {
			$text = $collected -join "`n"
		}

		$text = $text.TrimStart([char]0xFEFF)
		if ($text.Trim().Length -eq 0) { throw 'No input text was provided.' }

		$lang = if ($Language -eq 'Auto') { _getTextLanguage $text } else { $Language }
		Write-Verbose "Detected language: $lang"

		# YAML indentation is significant: trim only blank edges, not the first line's indent
		$text = if ($lang -eq 'Yaml') { $text.TrimEnd() -replace '^(?:[ \t]*\r?\n)+', '' } else { $text.Trim() }

		$formatted = switch ($lang) {
			'Json' { _formatJsonText $text $indentUnit }
			'Xml' { _formatXmlText  $text $indentUnit }
			'Html' { _formatHtmlText $text $indentUnit }
			'Yaml' {
				if ($UseTabs) { Write-Warning "YAML does not allow tabs for indentation; using $IndentSize spaces." }
				$result = _formatYamlText $text $IndentSize

				if (Get-Command ConvertFrom-Yaml -ErrorAction SilentlyContinue) {
					try { $before = ConvertFrom-Yaml -Yaml $text -AllDocuments -ErrorAction Stop }
					catch { throw "Input is not valid YAML: $($_.Exception.Message)" }
					$after = ConvertFrom-Yaml -Yaml $result -AllDocuments -ErrorAction Stop
					if ((ConvertTo-Json $before -Depth 100 -Compress) -ne (ConvertTo-Json $after -Depth 100 -Compress)) {
						Write-Warning 'The formatted YAML parses differently from the input. Check the result.'
					}
				}
				$result
			}
		}

		if ($Detailed) {
			[pscustomobject]@{ Language = $lang; Text = $formatted }
		}
		else {
			$formatted
		}
	}
}
