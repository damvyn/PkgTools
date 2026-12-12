function _formatHtmlRawBlock {
	# Re-indents a script/style body: drops blank edges and removes the common indentation.
	param([string] $Content, [int] $Level, [string] $IndentUnit)

	$lines = $Content -split "\r?\n"
	$lines = @($lines | ForEach-Object { $_.TrimEnd() })
	while ($lines.Count -gt 0 -and $lines[0] -eq '') { $lines = @($lines | Select-Object -Skip 1) }
	while ($lines.Count -gt 0 -and $lines[-1] -eq '') { $lines = @($lines | Select-Object -SkipLast 1) }
	if ($lines.Count -eq 0) { return @() }

	$minIndent = [int]::MaxValue
	foreach ($l in $lines) {
		if ($l.Trim() -eq '') { continue }
		$lead = ($l -replace '^(\s*).*$', '$1').Replace("`t", '    ').Length
		if ($lead -lt $minIndent) { $minIndent = $lead }
	}
	$pad = _getTextIndent $IndentUnit $Level
	$result = foreach ($l in $lines) {
		if ($l.Trim() -eq '') { '' }
		else {
			$expanded = $l.Replace("`t", '    ')
			$pad + $expanded.Substring([Math]::Min($minIndent, $expanded.Length))
		}
	}
	return @($result)
}
