function _getXmlDocument {
	# Parses XML safely: external DTDs/entities are never fetched, entity expansion is capped.
	param([string] $Text)

	$settings = New-Object System.Xml.XmlReaderSettings
	$settings.DtdProcessing = [System.Xml.DtdProcessing]::Parse
	$settings.XmlResolver = $null
	$settings.MaxCharactersFromEntities = 1000000
	$settings.IgnoreWhitespace = $true

	$doc = New-Object System.Xml.XmlDocument
	$doc.PreserveWhitespace = $false
	$doc.XmlResolver = $null
	$sr = New-Object System.IO.StringReader($Text)
	$reader = [System.Xml.XmlReader]::Create($sr, $settings)
	try { $doc.Load($reader) } finally { $reader.Dispose(); $sr.Dispose() }
	return $doc
}
