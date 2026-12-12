function _formatYamlText {
	<#
	Re-indents YAML block structure to a fixed width without changing content:
	  - nesting levels of mappings / sequences are normalized to IndentWidth spaces,
	  - "-   item" becomes "- item", nested "- - x" items are kept,
	  - indentless sequences (list at the same column as its key) stay indentless,
	  - block scalars (| and >) keep their inner relative indentation and trailing spaces,
	  - comments, document markers (---, ...), directives, tags, anchors and quoting are kept,
	  - trailing whitespace is removed (outside block scalars).
	YAML forbids tabs for indentation, so the width is always spaces.
	#>
	param([string] $Text, [int] $IndentWidth = 2)

	$W = $IndentWidth
	$lines = $Text -split '\r?\n'
	$out = New-Object System.Collections.Generic.List[string]
	# Stack of indentation columns seen so far: original column -> new column
	$stack = New-Object System.Collections.Generic.List[object]

	# Block scalar header after "key:", "- ", "? " or alone, with optional tag/anchor and comment
	$blockHeaderRx = '^(?<pre>(?:[^#]*?\S)?\s*:\s+|\?\s+)?(?:[!&]\S*\s+)*(?<ind>[|>](?:(?<n>[1-9])[+-]?|[+-](?<n2>[1-9])?)?)(?:\s+#.*)?\s*$'

	$mapColumn = {
		param([int] $Col, [bool] $Push)
		if ($Push) {
			while ($stack.Count -gt 0 -and $stack[$stack.Count - 1].Orig -gt $Col) { $stack.RemoveAt($stack.Count - 1) }
			if ($stack.Count -gt 0 -and $stack[$stack.Count - 1].Orig -eq $Col) { return $stack[$stack.Count - 1].New }
			$new = if ($stack.Count -eq 0) { 0 } else { $stack[$stack.Count - 1].New + $W }
			$stack.Add([pscustomobject]@{ Orig = $Col; New = $new })
			return $new
		}
		# Lookup only (comments must not change the structure)
		for ($k = $stack.Count - 1; $k -ge 0; $k--) {
			if ($stack[$k].Orig -eq $Col) { return $stack[$k].New }
			if ($stack[$k].Orig -lt $Col) { return $stack[$k].New + $W }
		}
		return 0
	}

	$i = 0
	$n = $lines.Count
	while ($i -lt $n) {
		$raw = $lines[$i].TrimEnd()
		$i++

		if ($raw.Trim().Length -eq 0) { $out.Add(''); continue }

		# Directives and document markers live at column 0 and reset the structure
		if ($raw -match '^%' -or $raw -match '^(?:---|\.\.\.)(?:\s|$)') {
			$stack.Clear()
			$out.Add($raw)
			$isDocStartBlock = $raw -match '^---\s+(?:[!&]\S*\s+)*[|>]'
			if (-not $isDocStartBlock) { continue }
			# "--- |" : root block scalar, keep its lines verbatim
			while ($i -lt $n -and $lines[$i] -notmatch '^(?:---|\.\.\.)(?:\s|$)') { $out.Add($lines[$i].TrimEnd()); $i++ }
			continue
		}

		$orig = $raw.Length - $raw.TrimStart(' ').Length
		$body = $raw.Substring($orig)

		if ($body.StartsWith('#')) {
			$out.Add((' ' * (& $mapColumn $orig $false)) + $body)
			continue
		}

		$newCol = & $mapColumn $orig $true

		# Sequence indicators: "- ", possibly nested "- - "
		$prefix = New-Object System.Text.StringBuilder
		$col = $orig
		$ncol = $newCol
		$dashOrig = -1
		$dashNew = -1
		while ($body -match '^-(?:\s+|$)') {
			$dashOrig = $col
			$dashNew = $ncol
			$adv = $Matches[0].Length
			$col += $adv
			$ncol += 2
			$body = $body.Substring($adv)
			if ($body.Length -eq 0) { [void]$prefix.Append('-') }
			else {
				[void]$prefix.Append('- ')
				# Lines aligned with the item content belong to it
				$null = & $mapColumn $col $true
				$stack[$stack.Count - 1].New = $ncol
			}
		}

		$m = [regex]::Match($body, $blockHeaderRx)
		if (-not $m.Success) {
			$out.Add((' ' * $newCol) + $prefix.ToString() + $body)
			continue
		}

		# ---- block scalar
		if ($m.Groups['pre'].Success -and $m.Groups['pre'].Value.Length -gt 0) {
			$parentOrig = $col; $parentNew = $ncol            # "key: |"
		}
		elseif ($dashOrig -ge 0) {
			$parentOrig = $dashOrig; $parentNew = $dashNew    # "- |"
		}
		else {
			$parentOrig = $col - 1; $parentNew = [Math]::Max(0, $ncol - $W)
		}

		# Collect the content: blank lines and lines indented deeper than the parent
		$content = New-Object System.Collections.Generic.List[string]
		while ($i -lt $n) {
			$l = $lines[$i]
			if ($l.Trim().Length -gt 0 -and ($l.Length - $l.TrimStart(' ').Length) -le $parentOrig) { break }
			$content.Add($l)
			$i++
		}

		# Trailing blank lines belong to the document, not the scalar (unless "keep" chomping)
		$trailing = 0
		if ($m.Groups['ind'].Value -notmatch '\+') {
			while ($content.Count -gt 0 -and $content[$content.Count - 1].Trim().Length -eq 0) {
				$content.RemoveAt($content.Count - 1); $trailing++
			}
		}

		$explicit = if ($m.Groups['n'].Success) { [int]$m.Groups['n'].Value }
		elseif ($m.Groups['n2'].Success) { [int]$m.Groups['n2'].Value }
		else { 0 }

		if ($explicit -gt 0) {
			$base = $parentOrig + $explicit
			$newWidth = if ($W -le 9) { $W } else { $explicit }
			$newBase = $parentNew + $newWidth
			$indicator = $m.Groups['ind'].Value -replace '[1-9]', [string]$newWidth
			$body = $body.Substring(0, $m.Groups['ind'].Index) + $indicator + $body.Substring($m.Groups['ind'].Index + $m.Groups['ind'].Length)
		}
		else {
			$base = -1
			foreach ($l in $content) {
				if ($l.Trim().Length -gt 0) { $base = $l.Length - $l.TrimStart(' ').Length; break }
			}
			$newBase = $parentNew + $W
		}

		$out.Add((' ' * $newCol) + $prefix.ToString() + $body.TrimEnd())
		foreach ($l in $content) {
			$lead = $l.Length - $l.TrimStart(' ').Length
			if ($base -lt 0 -or ($l.Trim().Length -eq 0 -and $l.Length -le $base)) { $out.Add('') }
			elseif ($lead -ge $base) { $out.Add((' ' * $newBase) + $l.Substring($base)) }
			else { $out.Add((' ' * $newBase) + $l.TrimStart(' ')) }
		}
		for ($t = 0; $t -lt $trailing; $t++) { $out.Add('') }
	}

	# Drop trailing blank lines of the document
	while ($out.Count -gt 0 -and $out[$out.Count - 1] -eq '') { $out.RemoveAt($out.Count - 1) }
	return ($out -join "`n")
}
