param(
    [string]$Batch = "G:\Autodesk\3ds Max 2026\3dsmaxbatch.exe",
    [string]$OutputDirectory = (Join-Path $env:TEMP ("BodyFaceQA-" + [guid]::NewGuid()))
)
$ErrorActionPreference = "Stop"
$dir = [IO.Directory]::CreateDirectory($OutputDirectory).FullName
$previous = $env:RK_TEST_OUT
try {
    $env:RK_TEST_OUT = $dir
    foreach ($name in @("Install", "Acceptance")) {
        $scriptPath = Join-Path $PSScriptRoot "$name.ms"
        $log = Join-Path $dir "$name.log"
        $report = Join-Path $dir "$name.result"
        if (Test-Path -LiteralPath $report) { Remove-Item -LiteralPath $report }
        $process = Start-Process -FilePath $Batch -ArgumentList @(
            ('"{0}"' -f $scriptPath), "-listenerLog", ('"{0}"' -f $log)
        ) -PassThru -WindowStyle Hidden
        $process.WaitForExit()
        if ($process.ExitCode -ne 0 -or !(Test-Path -LiteralPath $report)) {
            throw "Max batch failed. Inspect $log"
        }
        $result = [IO.File]::ReadAllText($report)
        if ($result -ne "PASS") { throw $result }
        Write-Output "$name passed"
    }
    Write-Output $dir
} finally {
    $env:RK_TEST_OUT = $previous
}
