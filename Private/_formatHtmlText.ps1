function _formatHtmlText {
	# Formats HTML: block elements indented on their own lines, inline content kept on the text line.
	param([string] $Text, [string] $IndentUnit)

	$tokens = _getHtmlTokens $Text
	$out = New-Object System.Collections.Generic.List[string]
	$line = New-Object System.Text.StringBuilder
	$level = 0
	$maxInline = 120

	$flush = {
		$s = $line.ToString().Trim()
		if ($s.Length -gt 0) { $out.Add((_getTextIndent $IndentUnit $level) + $s) }
		[void]$line.Clear()
	}
	$appendText = {
		param([string] $s)
		$s = [regex]::Replace($s, '\s+', ' ')
		if ($line.Length -eq 0) { $s = $s.TrimStart() }
		[void]$line.Append($s)
	}

	$n = $tokens.Count
	for ($i = 0; $i -lt $n; $i++) {
		$tok = $tokens[$i]

		switch ($tok.Type) {
			'comment' { & $flush; $out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw.Trim()); break }
			'decl' { & $flush; $out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw.Trim()); break }

			'text' { & $appendText $tok.Raw; break }

			'raw' {
				if ($script:HtmlVerbatimTags -contains $tok.Name) {
					[void]$line.Append($tok.Raw)       # <pre>/<textarea>: exact
				}
				else {
					foreach ($l in (_formatHtmlRawBlock $tok.Raw $level $IndentUnit)) { $out.Add($l) }
				}
				break
			}

			'open' {
				if (_testHtmlInlineToken $tok) { [void]$line.Append($tok.Raw); break }

				$isVoid = $tok.SelfClose -or ($script:HtmlVoidTags -contains $tok.Name)
				& $flush

				if ($isVoid) { $out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw); break }

				if ($script:HtmlVerbatimTags -contains $tok.Name) {
					# Keep <pre>...</pre> on one logical line so its whitespace is untouched
					$sb = New-Object System.Text.StringBuilder($tok.Raw)
					$j = $i + 1
					while ($j -lt $n -and -not ($tokens[$j].Type -eq 'close' -and $tokens[$j].Name -eq $tok.Name)) {
						[void]$sb.Append($tokens[$j].Raw); $j++
					}
					if ($j -lt $n) { [void]$sb.Append($tokens[$j].Raw) }
					$out.Add((_getTextIndent $IndentUnit $level) + $sb.ToString())
					$i = $j
					break
				}

				if ($script:HtmlRawTextTags -contains $tok.Name) {
					$body = if ($i + 1 -lt $n -and $tokens[$i + 1].Type -eq 'raw') { $tokens[$i + 1].Raw } else { '' }
					if ($body.Trim() -eq '') {
						# <script src="..."></script> on one line
						$closeRaw = "</$($tok.Name)>"
						$skip = 0
						if ($i + 1 -lt $n -and $tokens[$i + 1].Type -eq 'raw') { $skip++ }
						if ($i + 1 + $skip -lt $n -and $tokens[$i + 1 + $skip].Type -eq 'close') {
							$closeRaw = $tokens[$i + 1 + $skip].Raw; $skip++
						}
						$out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw + $closeRaw)
						$i += $skip
						break
					}
					$out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw)
					$level++
					break
				}

				# Short block element holding only text/inline content -> keep on one line
				$j = $i + 1; $depth = 0; $ok = $false
				$sb = New-Object System.Text.StringBuilder
				while ($j -lt $n) {
					$t = $tokens[$j]
					if ($t.Type -eq 'close' -and $t.Name -eq $tok.Name -and $depth -eq 0) { $ok = $true; break }
					if (-not (_testHtmlInlineToken $t)) { break }
					if ($t.Type -eq 'text') { [void]$sb.Append([regex]::Replace($t.Raw, '\s+', ' ')) }
					else { [void]$sb.Append($t.Raw) }
					if ($sb.Length -gt $maxInline) { break }
					$j++
				}
				if ($ok) {
					$oneLine = $tok.Raw + $sb.ToString().Trim() + $tokens[$j].Raw
					if ($oneLine.Length + (_getTextIndent $IndentUnit $level).Length -le $maxInline + 40) {
						$out.Add((_getTextIndent $IndentUnit $level) + $oneLine)
						$i = $j
						break
					}
				}

				$out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw)
				$level++
				break
			}

			'close' {
				if (_testHtmlInlineToken $tok) { [void]$line.Append($tok.Raw); break }
				& $flush
				if ($script:HtmlVoidTags -contains $tok.Name) { $out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw); break }  # stray </br>
				$level = [Math]::Max(0, $level - 1)
				$out.Add((_getTextIndent $IndentUnit $level) + $tok.Raw)
				break
			}
		}
	}
	& $flush
	return ($out -join "`n")
}
