function Show-StructuredText {
	<#
.SYNOPSIS
    Formats JSON, XML, HTML or YAML text and shows it page by page (Format-StructuredText | more).

.DESCRIPTION
    Takes the same input and parameters as Format-StructuredText and sends the result to
    'more'. Alias: formatted

.EXAMPLE
    (Invoke-WebRequest https://api.github.com/repos/PowerShell/PowerShell).Content | formatted

.EXAMPLE
    formatted -Path .\docker-compose.yml -IndentSize 4
#>
	[CmdletBinding(DefaultParameterSetName = 'Text')]
	[Alias('formatted')]
	param(
		[Parameter(ParameterSetName = 'Text', Position = 0, ValueFromPipeline = $true)]
		[AllowEmptyString()]
		[AllowNull()]
		[string[]] $InputObject,

		[Parameter(ParameterSetName = 'File', Mandatory = $true)]
		[string] $Path,

		[ValidateSet('Auto', 'Json', 'Xml', 'Html', 'Yaml')]
		[string] $Language = 'Auto',

		[ValidateRange(1, 16)]
		[int] $IndentSize = 2,

		[switch] $UseTabs
	)

	begin {
		$collected = New-Object System.Collections.Generic.List[string]
	}

	process {
		if ($PSCmdlet.ParameterSetName -eq 'Text' -and $null -ne $InputObject) {
			foreach ($s in $InputObject) { $collected.Add($s) }
		}
	}

	end {
		$params = @{} + $PSBoundParameters
		[void]$params.Remove('InputObject')
		if ($PSCmdlet.ParameterSetName -eq 'Text') { $params['InputObject'] = $collected.ToArray() }

		(Format-StructuredText @params) -split "`n" | more
	}
}
