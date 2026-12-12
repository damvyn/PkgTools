function _formatXmlText {
	# Parses XML and writes it back indented. The declaration is kept only if the input had one.
	param([string] $Text, [string] $IndentUnit)

	$doc = _getXmlDocument $Text
	$hasDeclaration = $doc.FirstChild -is [System.Xml.XmlDeclaration]

	$settings = New-Object System.Xml.XmlWriterSettings
	$settings.Indent = $true
	$settings.IndentChars = $IndentUnit
	$settings.NewLineChars = "`n"
	$settings.NewLineHandling = [System.Xml.NewLineHandling]::Replace
	$settings.OmitXmlDeclaration = -not $hasDeclaration
	$settings.Encoding = New-Object System.Text.UTF8Encoding($false)

	# Write to a UTF-8 stream (a StringWriter would force encoding="utf-16" in the declaration)
	$ms = New-Object System.IO.MemoryStream
	$writer = [System.Xml.XmlWriter]::Create($ms, $settings)
	try { $doc.Save($writer) } finally { $writer.Dispose() }
	$out = (New-Object System.Text.UTF8Encoding($false)).GetString($ms.ToArray())
	$ms.Dispose()

	# Keep the original encoding name in the declaration
	if ($hasDeclaration -and $doc.FirstChild.Encoding) {
		$out = $out -replace '^(<\?xml[^>]*encoding=")[^"]*', ('${1}' + $doc.FirstChild.Encoding)
	}
	return $out
}
