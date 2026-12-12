# Tag sets used by the HTML formatter helpers (module scope).
$script:HtmlVoidTags = @('area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta',
	'param', 'source', 'track', 'wbr', 'keygen', 'command')
$script:HtmlInlineTags = @('a', 'abbr', 'b', 'bdi', 'bdo', 'br', 'cite', 'code', 'data', 'dfn', 'em',
	'i', 'img', 'kbd', 'mark', 'q', 's', 'samp', 'small', 'span', 'strong', 'sub', 'sup', 'time',
	'u', 'var', 'wbr', 'del', 'ins', 'label', 'font', 'tt', 'big', 'strike', 'acronym')
$script:HtmlVerbatimTags = @('pre', 'textarea')   # content kept byte for byte
$script:HtmlRawTextTags = @('script', 'style')    # content re-indented, never parsed as HTML
