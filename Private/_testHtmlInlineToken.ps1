function _testHtmlInlineToken {
	# $true for text and inline-element tokens (they stay within the current text line).
	param($Tok)

	if ($Tok.Type -eq 'text') { return $true }
	if (($Tok.Type -eq 'open' -or $Tok.Type -eq 'close') -and $script:HtmlInlineTags -contains $Tok.Name) { return $true }
	return $false
}
