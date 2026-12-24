# ZCode 4.2 puts everything started from inside it into a job object with
# KILL_ON_JOB_CLOSE and no breakaway: the agent's tools, the SessionStart
# hook, the heartbeat daemon, and everything THEY start. A restart that
# begins inside that job kills ZCode and is killed with it in the same
# instant, so it never reaches the relaunch (observed 2026-12-24: the app
# was closed every time and had to be reopened by hand, from a shortcut
# without the debug port, and the next daemon closed it again).
# These two helpers let a script detect that situation and hand its work to
# a copy of itself that the job cannot reach. Dot-source the file.

# True when this PowerShell runs inside a job that kills everything in it
# when the owning process exits and does not let children leave.
function Test-InKillOnCloseJob {
  try {
    if (-not ('ZrtJob.Native' -as [type])) {
      Add-Type -Namespace ZrtJob -Name Native -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError=true)] public static extern bool IsProcessInJob(IntPtr hProcess, IntPtr hJob, out bool result);
[DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr GetCurrentProcess();
[DllImport("kernel32.dll", SetLastError=true)] public static extern bool QueryInformationJobObject(IntPtr hJob, int infoClass, out JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, int cb, out int returned);
[StructLayout(LayoutKind.Sequential)] public struct JOBOBJECT_BASIC_LIMIT_INFORMATION { public long PerProcessUserTimeLimit; public long PerJobUserTimeLimit; public uint LimitFlags; public UIntPtr MinimumWorkingSetSize; public UIntPtr MaximumWorkingSetSize; public uint ActiveProcessLimit; public UIntPtr Affinity; public uint PriorityClass; public uint SchedulingClass; }
[StructLayout(LayoutKind.Sequential)] public struct IO_COUNTERS { public ulong ReadOperationCount; public ulong WriteOperationCount; public ulong OtherOperationCount; public ulong ReadTransferCount; public ulong WriteTransferCount; public ulong OtherTransferCount; }
[StructLayout(LayoutKind.Sequential)] public struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION { public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation; public IO_COUNTERS IoInfo; public UIntPtr ProcessMemoryLimit; public UIntPtr JobMemoryLimit; public UIntPtr PeakProcessMemoryUsed; public UIntPtr PeakJobMemoryUsed; }
'@
    }
    $inJob = $false
    [void][ZrtJob.Native]::IsProcessInJob([ZrtJob.Native]::GetCurrentProcess(), [IntPtr]::Zero, [ref]$inJob)
    if (-not $inJob) { return $false }
    $info = New-Object ZrtJob.Native+JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    $ret = 0
    $size = [System.Runtime.InteropServices.Marshal]::SizeOf($info)
    if (-not [ZrtJob.Native]::QueryInformationJobObject([IntPtr]::Zero, 9, [ref]$info, $size, [ref]$ret)) { return $false }
    $flags = $info.BasicLimitInformation.LimitFlags
    # KILL_ON_JOB_CLOSE set, and neither BREAKAWAY_OK nor SILENT_BREAKAWAY_OK
    return [bool](($flags -band 0x2000) -and -not ($flags -band 0x1800))
  } catch {
    return $false
  }
}

# Start $CommandLine through the WMI service, so the new process belongs to
# that service and not to the job this script runs in. $true once it exists.
function Start-OutsideJob([string]$CommandLine) {
  try {
    $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $CommandLine } -ErrorAction Stop
    return ($r.ReturnValue -eq 0)
  } catch {
    return $false
  }
}
