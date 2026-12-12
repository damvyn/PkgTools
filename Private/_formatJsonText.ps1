function _formatJsonText {
	# Re-indents JSON token by token, keeping numbers, key order and escapes exactly as written.
	param([string] $Text, [string] $IndentUnit)

	if (-not (_testJsonText $Text)) { throw 'Input is not valid JSON.' }

	$tokens = [regex]::Matches($Text, '"(?:[^"\\]|\\.)*"|[{}\[\],:]|[^\s{}\[\],:"]+')
	$sb = New-Object System.Text.StringBuilder
	$level = 0
	$count = $tokens.Count

	for ($i = 0; $i -lt $count; $i++) {
		$tok = $tokens[$i].Value
		switch ($tok) {
			{ $_ -eq '{' -or $_ -eq '[' } {
				$closer = if ($tok -eq '{') { '}' } else { ']' }
				if ($i + 1 -lt $count -and $tokens[$i + 1].Value -eq $closer) {
					[void]$sb.Append($tok).Append($closer)   # empty {} or []
					$i++
				}
				else {
					$level++
					[void]$sb.Append($tok).Append("`n").Append((_getTextIndent $IndentUnit $level))
				}
				break
			}
			{ $_ -eq '}' -or $_ -eq ']' } {
				$level--
				[void]$sb.Append("`n").Append((_getTextIndent $IndentUnit $level)).Append($tok)
				break
			}
			',' { [void]$sb.Append(',').Append("`n").Append((_getTextIndent $IndentUnit $level)); break }
			':' { [void]$sb.Append(': '); break }
			default { [void]$sb.Append($tok) }
		}
	}
	return $sb.ToString()
}
