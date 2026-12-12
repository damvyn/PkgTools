function _testYamlText {
	# Heuristic: $true if the first meaningful line looks like YAML block syntax
	# (document marker, directive, sequence item or 'key:' mapping entry).
	param([string] $Text)

	foreach ($line in ($Text -split '\r?\n')) {
		$t = $line.Trim()
		if ($t.Length -eq 0 -or $t.StartsWith('#')) { continue }

		if ($line -match '^(?:---|\.\.\.)(?:\s|$)' -or $line -match '^%(?:YAML|TAG)\s') { return $true }
		if ($t -match '^-(?:\s|$)') { return $true }
		if ($t -match '^(?:"(?:[^"\\]|\\.)*"|''(?:[^'']|'''')*''|[^\s#:\[\]{},"''][^#]*?)\s*:(?:\s|$)') { return $true }
		return $false
	}
	return $false
}
