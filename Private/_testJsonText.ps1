function _testJsonText {
	# $true if the text parses as JSON.
	param([string] $Text)

	try { $null = ConvertFrom-Json -InputObject $Text -ErrorAction Stop; return $true }
	catch { return $false }
}
