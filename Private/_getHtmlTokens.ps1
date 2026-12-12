function _getHtmlTokens {
	# Forgiving HTML tokenizer: comment, decl, open, close, raw (script/style/pre/textarea body) and text.
	param([string] $Text)

	$tokens = New-Object System.Collections.Generic.List[object]
	$rx = New-Object System.Text.RegularExpressions.Regex(
		'(?:(?<comment><!--.*?-->)|(?<decl><![^>]*>|<\?[^>]*>)|(?<close></\s*(?<cname>[a-zA-Z][\w:.-]*)[^>]*>)|(?<open><(?<oname>[a-zA-Z][\w:.-]*)(?:[^>"'']|"[^"]*"|''[^'']*'')*>)|(?<text>[^<]+)|(?<lt><))',
		[System.Text.RegularExpressions.RegexOptions]::Singleline)

	# The 'text' and 'lt' alternatives match any character, so matches are contiguous and can be
	# walked with NextMatch(). (Calling Match(text, pos) per token is O(n) each on .NET Core.)
	$m = $rx.Match($Text)
	while ($m.Success) {
		$pos = $m.Index + $m.Length
		$next = $null

		if ($m.Groups['comment'].Success) { $tokens.Add(@{ Type = 'comment'; Raw = $m.Value }) }
		elseif ($m.Groups['decl'].Success) { $tokens.Add(@{ Type = 'decl'; Raw = $m.Value }) }
		elseif ($m.Groups['close'].Success) {
			$tokens.Add(@{ Type = 'close'; Name = $m.Groups['cname'].Value.ToLowerInvariant(); Raw = $m.Value })
		}
		elseif ($m.Groups['open'].Success) {
			$name = $m.Groups['oname'].Value.ToLowerInvariant()
			$selfClose = $m.Value -match '/\s*>$'
			$tokens.Add(@{ Type = 'open'; Name = $name; Raw = $m.Value; SelfClose = $selfClose })

			if (-not $selfClose -and ($script:HtmlVerbatimTags -contains $name -or $script:HtmlRawTextTags -contains $name)) {
				# Grab everything up to the matching close tag as one raw block
				$closeRx = New-Object System.Text.RegularExpressions.Regex(
					"</\s*$([regex]::Escape($name))\s*>", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
				$cm = $closeRx.Match($Text, $pos)
				$end = if ($cm.Success) { $cm.Index } else { $Text.Length }
				$tokens.Add(@{ Type = 'raw'; Name = $name; Raw = $Text.Substring($pos, $end - $pos) })
				if ($cm.Success) {
					$tokens.Add(@{ Type = 'close'; Name = $name; Raw = $cm.Value })
					$next = $rx.Match($Text, $cm.Index + $cm.Length)
				}
				else { break }
			}
		}
		else { $tokens.Add(@{ Type = 'text'; Raw = $m.Value }) }   # text or a stray '<'

		$m = if ($null -ne $next) { $next } else { $m.NextMatch() }
	}
	return , $tokens
}
