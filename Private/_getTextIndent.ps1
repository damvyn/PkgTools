function _getTextIndent {
	# Returns the indentation string for a nesting level.
	param([string] $Unit, [int] $Level)

	if ($Level -le 0) { return '' }
	return $Unit * $Level
}
