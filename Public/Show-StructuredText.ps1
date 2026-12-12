function Show-StructuredText {
	<#
.SYNOPSIS
    Formats JSON, XML, HTML or YAML text and shows it page by page, like 'Format-StructuredText | more'.

.DESCRIPTION
    Takes the same input and parameters as Format-StructuredText and shows the result with
    Out-Host -Paging: <Space> next page, <Enter> next line, Q quit. Alias: formatted

    Paging is done by PowerShell itself rather than more.com, so non-ASCII text (Cyrillic, CJK,
    accented letters) is shown correctly: more.com reads its input in the console's legacy code
    page and garbles anything outside it. Hosts without paging support (e.g. the ISE) get the
    text without paging.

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

		$lines = (Format-StructuredText @params) -split "`n"
		try {
			$lines | Out-Host -Paging -ErrorAction Stop
		}
		catch {
			# Q (HaltCommandException) and Ctrl+C (PipelineStoppedException) end paging: don't print the rest
			if ($_.Exception -is [System.Management.Automation.HaltCommandException] -or
				$_.Exception -is [System.Management.Automation.PipelineStoppedException]) { return }
			Write-Verbose "Paging is not available in this host: $($_.Exception.Message)"
			$lines | Out-Host
		}
	}
}
