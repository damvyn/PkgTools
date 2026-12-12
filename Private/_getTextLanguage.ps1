function _getTextLanguage {
	# Detects whether text is JSON, XML, HTML or YAML.
	param([string] $Text)

	$htmlRootNames = @(
		'html', 'head', 'body', 'div', 'span', 'p', 'a', 'table', 'thead', 'tbody', 'tr', 'td', 'th',
		'ul', 'ol', 'li', 'section', 'article', 'nav', 'header', 'footer', 'main', 'aside', 'form',
		'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'img', 'br', 'script', 'style', 'meta', 'link', 'title',
		'button', 'input', 'label', 'select', 'textarea', 'pre', 'code', 'em', 'strong', 'b', 'i',
		'figure', 'video', 'audio', 'canvas', 'svg', 'iframe', 'template', 'dl', 'dt', 'dd'
	)

	$t = $Text.TrimStart()
	if ($t.Length -eq 0) { throw 'Input is empty.' }
	$first = $t[0]

	if ($first -eq '{' -or $first -eq '[') {
		if (_testJsonText $t) { return 'Json' }
		throw 'Input looks like JSON but is not valid JSON. (For YAML flow syntax use -Language Yaml.)'
	}

	if ($first -eq '<') {
		if ($t -match '^<\?xml\b') { return 'Xml' }
		if ($t -match '^(?:<!--.*?-->\s*)*<!DOCTYPE\s+html\b' -or $t -match '^(?:<!--.*?-->\s*)*<html\b') {
			return 'Html'
		}
		try {
			$doc = _getXmlDocument $t
			$root = $doc.DocumentElement
			if ($null -ne $root -and [string]::IsNullOrEmpty($root.NamespaceURI) -and
				$htmlRootNames -contains $root.LocalName.ToLowerInvariant()) {
				return 'Html'     # well-formed fragment made of HTML elements, e.g. <div>...</div>
			}
			return 'Xml'
		}
		catch {
			if ($t -match '<[a-zA-Z][\w:-]*[\s/>]') { return 'Html' }
			throw "Input starts with '<' but is neither well-formed XML nor recognizable HTML."
		}
	}

	# Top-level JSON scalars ("text", 42, true, null)
	if (_testJsonText $t) { return 'Json' }
	if (_testYamlText $Text) { return 'Yaml' }
	throw 'Could not detect the input language (expected JSON, XML, HTML or YAML).'
}
