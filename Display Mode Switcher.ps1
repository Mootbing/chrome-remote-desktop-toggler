$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class DisplayMode {
    private const int ENUM_CURRENT_SETTINGS = -1;
    private const int DM_PELSWIDTH = 0x80000;
    private const int DM_PELSHEIGHT = 0x100000;
    private const int CDS_UPDATEREGISTRY = 0x01;
    private const int CDS_TEST = 0x02;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
        public int dmFields;
        public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType;
        public int dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int ChangeDisplaySettings(ref DEVMODE devMode, int flags);

    private static DEVMODE CurrentMode() {
        DEVMODE mode = new DEVMODE();
        mode.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(null, ENUM_CURRENT_SETTINGS, ref mode))
            throw new InvalidOperationException("Windows could not read the primary display settings.");
        return mode;
    }

    public static string Current() {
        DEVMODE mode = CurrentMode();
        return mode.dmPelsWidth + " x " + mode.dmPelsHeight;
    }

    public static bool Supports(int width, int height) {
        for (int index = 0; ; index++) {
            DEVMODE mode = new DEVMODE();
            mode.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
            if (!EnumDisplaySettings(null, index, ref mode)) return false;
            if (mode.dmPelsWidth == width && mode.dmPelsHeight == height) return true;
        }
    }

    public static void Set(int width, int height) {
        DEVMODE mode = CurrentMode();
        mode.dmPelsWidth = width;
        mode.dmPelsHeight = height;
        mode.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT;
        int test = ChangeDisplaySettings(ref mode, CDS_TEST);
        if (test != 0)
            throw new InvalidOperationException(width + " x " + height + " is not supported (Windows code " + test + ").");
        int result = ChangeDisplaySettings(ref mode, CDS_UPDATEREGISTRY);
        if (result != 0)
            throw new InvalidOperationException("Windows could not change resolution (code " + result + ").");
    }
}

public static class DisplayScale {
    private const uint QDC_ONLY_ACTIVE_PATHS = 0x00000002;
    private const int DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME = 1;
    private const int DISPLAYCONFIG_DEVICE_INFO_GET_DPI_SCALE = -3;
    private const int DISPLAYCONFIG_DEVICE_INFO_SET_DPI_SCALE = -4;
    private static readonly int[] ScalePercentages = {
        100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500
    };

    [StructLayout(LayoutKind.Sequential)]
    private struct LUID {
        public uint LowPart;
        public int HighPart;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_RATIONAL {
        public uint Numerator;
        public uint Denominator;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_PATH_SOURCE_INFO {
        public LUID adapterId;
        public uint id;
        public uint modeInfoIdx;
        public uint statusFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_PATH_TARGET_INFO {
        public LUID adapterId;
        public uint id;
        public uint modeInfoIdx;
        public uint outputTechnology;
        public uint rotation;
        public uint scaling;
        public DISPLAYCONFIG_RATIONAL refreshRate;
        public uint scanLineOrdering;
        [MarshalAs(UnmanagedType.Bool)] public bool targetAvailable;
        public uint statusFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_PATH_INFO {
        public DISPLAYCONFIG_PATH_SOURCE_INFO sourceInfo;
        public DISPLAYCONFIG_PATH_TARGET_INFO targetInfo;
        public uint flags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_MODE_INFO {
        public uint infoType;
        public uint id;
        public LUID adapterId;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 48)] public byte[] modeInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_DEVICE_INFO_HEADER {
        public int type;
        public uint size;
        public LUID adapterId;
        public uint id;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DISPLAYCONFIG_SOURCE_DEVICE_NAME {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string viewGdiDeviceName;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_GET_DPI_SCALE {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        public int minScaleRel;
        public int curScaleRel;
        public int maxScaleRel;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_SET_DPI_SCALE {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        public int scaleRel;
    }

    [DllImport("user32.dll")]
    private static extern int GetDisplayConfigBufferSizes(uint flags, out uint pathCount, out uint modeCount);

    [DllImport("user32.dll")]
    private static extern int QueryDisplayConfig(
        uint flags,
        ref uint pathCount,
        [Out] DISPLAYCONFIG_PATH_INFO[] paths,
        ref uint modeCount,
        [Out] DISPLAYCONFIG_MODE_INFO[] modes,
        IntPtr topologyId);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int DisplayConfigGetDeviceInfo(ref DISPLAYCONFIG_SOURCE_DEVICE_NAME request);

    [DllImport("user32.dll")]
    private static extern int DisplayConfigGetDeviceInfo(ref DISPLAYCONFIG_GET_DPI_SCALE request);

    [DllImport("user32.dll")]
    private static extern int DisplayConfigSetDeviceInfo(ref DISPLAYCONFIG_SET_DPI_SCALE request);

    private static DISPLAYCONFIG_PATH_SOURCE_INFO FindSource(string gdiDeviceName) {
        for (int attempt = 0; attempt < 3; attempt++) {
            uint pathCount, modeCount;
            int result = GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, out pathCount, out modeCount);
            if (result != 0)
                throw new InvalidOperationException("Windows could not size the display configuration (code " + result + ").");

            DISPLAYCONFIG_PATH_INFO[] paths = new DISPLAYCONFIG_PATH_INFO[pathCount];
            DISPLAYCONFIG_MODE_INFO[] modes = new DISPLAYCONFIG_MODE_INFO[modeCount];
            result = QueryDisplayConfig(
                QDC_ONLY_ACTIVE_PATHS,
                ref pathCount,
                paths,
                ref modeCount,
                modes,
                IntPtr.Zero);

            if (result == 122) continue;
            if (result != 0)
                throw new InvalidOperationException("Windows could not read the display configuration (code " + result + ").");

            for (int index = 0; index < pathCount; index++) {
                DISPLAYCONFIG_SOURCE_DEVICE_NAME name = new DISPLAYCONFIG_SOURCE_DEVICE_NAME();
                name.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME;
                name.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_SOURCE_DEVICE_NAME));
                name.header.adapterId = paths[index].sourceInfo.adapterId;
                name.header.id = paths[index].sourceInfo.id;
                if (DisplayConfigGetDeviceInfo(ref name) == 0 &&
                    String.Equals(name.viewGdiDeviceName, gdiDeviceName, StringComparison.OrdinalIgnoreCase))
                    return paths[index].sourceInfo;
            }

            throw new InvalidOperationException("Windows could not find the primary display in the active display paths.");
        }

        throw new InvalidOperationException("The display configuration kept changing; try the preset again.");
    }

    private static DISPLAYCONFIG_GET_DPI_SCALE ReadScaleInfo(string gdiDeviceName) {
        DISPLAYCONFIG_PATH_SOURCE_INFO source = FindSource(gdiDeviceName);
        DISPLAYCONFIG_GET_DPI_SCALE info = new DISPLAYCONFIG_GET_DPI_SCALE();
        info.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_DPI_SCALE;
        info.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_GET_DPI_SCALE));
        info.header.adapterId = source.adapterId;
        info.header.id = source.id;
        int result = DisplayConfigGetDeviceInfo(ref info);
        if (result != 0)
            throw new InvalidOperationException("Windows could not read display scaling (code " + result + ").");
        return info;
    }

    private static int PercentageIndex(int percentage) {
        for (int index = 0; index < ScalePercentages.Length; index++)
            if (ScalePercentages[index] == percentage) return index;
        return -1;
    }

    public static int Current(string gdiDeviceName) {
        DISPLAYCONFIG_GET_DPI_SCALE info = ReadScaleInfo(gdiDeviceName);
        int index = -info.minScaleRel + info.curScaleRel;
        if (index < 0 || index >= ScalePercentages.Length)
            throw new InvalidOperationException("Windows returned an unknown display scaling value.");
        return ScalePercentages[index];
    }

    public static int Set(string gdiDeviceName, int percentage) {
        int index = PercentageIndex(percentage);
        if (index < 0)
            throw new InvalidOperationException(percentage + "% is not a standard Windows scaling value.");

        DISPLAYCONFIG_GET_DPI_SCALE info = ReadScaleInfo(gdiDeviceName);
        int relativeScale = index + info.minScaleRel;
        if (relativeScale < info.minScaleRel || relativeScale > info.maxScaleRel)
            throw new InvalidOperationException(percentage + "% scaling is not supported by this display.");

        DISPLAYCONFIG_SET_DPI_SCALE request = new DISPLAYCONFIG_SET_DPI_SCALE();
        request.header.type = DISPLAYCONFIG_DEVICE_INFO_SET_DPI_SCALE;
        request.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_SET_DPI_SCALE));
        request.header.adapterId = info.header.adapterId;
        request.header.id = info.header.id;
        request.scaleRel = relativeScale;
        int result = DisplayConfigSetDeviceInfo(ref request);
        if (result != 0)
            throw new InvalidOperationException("Windows could not change display scaling (code " + result + ").");

        int actual = Current(gdiDeviceName);
        if (actual != percentage)
            throw new InvalidOperationException("Windows kept display scaling at " + actual + "% instead of " + percentage + "%.");
        return actual;
    }
}

public static class AudioMute {
    private enum EDataFlow { Render, Capture, All }
    private enum ERole { Console, Multimedia, Communications }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class MMDeviceEnumerator { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator {
        [PreserveSig] int EnumAudioEndpoints(EDataFlow dataFlow, uint stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(EDataFlow dataFlow, ERole role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object instance);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioEndpointVolume {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int UnregisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int GetChannelCount(out uint count);
        [PreserveSig] int SetMasterVolumeLevel(float level, ref Guid context);
        [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid context);
        [PreserveSig] int GetMasterVolumeLevel(out float level);
        [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
        [PreserveSig] int SetChannelVolumeLevel(uint channel, float level, ref Guid context);
        [PreserveSig] int SetChannelVolumeLevelScalar(uint channel, float level, ref Guid context);
        [PreserveSig] int GetChannelVolumeLevel(uint channel, out float level);
        [PreserveSig] int GetChannelVolumeLevelScalar(uint channel, out float level);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid context);
    }

    public static void Mute() {
        IMMDeviceEnumerator enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
        IMMDevice device;
        Marshal.ThrowExceptionForHR(enumerator.GetDefaultAudioEndpoint(EDataFlow.Render, ERole.Multimedia, out device));
        Guid iid = typeof(IAudioEndpointVolume).GUID;
        object instance;
        Marshal.ThrowExceptionForHR(device.Activate(ref iid, 23, IntPtr.Zero, out instance));
        IAudioEndpointVolume volume = (IAudioEndpointVolume)instance;
        Guid context = Guid.Empty;
        Marshal.ThrowExceptionForHR(volume.SetMute(true, ref context));
        Marshal.ReleaseComObject(volume);
        Marshal.ReleaseComObject(device);
        Marshal.ReleaseComObject(enumerator);
    }
}
'@

function Set-Brightness([byte]$Percent) {
    $methods = @(Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods -ErrorAction SilentlyContinue)
    if ($methods.Count -eq 0) { return $false }
    foreach ($method in $methods) {
        Invoke-CimMethod -InputObject $method -MethodName WmiSetBrightness `
            -Arguments @{ Timeout = [uint32]1; Brightness = $Percent } -ErrorAction Stop | Out-Null
    }
    return $true
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Display Presets'
$form.ClientSize = New-Object System.Drawing.Size(500, 230)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.MinimizeBox = $false
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$title = New-Object System.Windows.Forms.Label
$title.Text = 'Choose a display preset'
$title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 15)
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(22, 18)
$form.Controls.Add($title)

$current = New-Object System.Windows.Forms.Label
$current.AutoSize = $true
$current.Location = New-Object System.Drawing.Point(25, 53)
$form.Controls.Add($current)

$status = New-Object System.Windows.Forms.Label
$status.AutoSize = $false
$status.Size = New-Object System.Drawing.Size(452, 55)
$status.Location = New-Object System.Drawing.Point(25, 165)
$status.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($status)

function Update-Current {
    try {
        $scale = [DisplayScale]::Current([System.Windows.Forms.Screen]::PrimaryScreen.DeviceName)
        $current.Text = "Current: $([DisplayMode]::Current()), $scale% zoom"
    }
    catch {
        $current.Text = "Current resolution: $([DisplayMode]::Current()) (zoom unavailable)"
    }
}

function Apply-Preset([int]$Width, [int]$Height, [int]$ScalePercent, [byte]$Brightness) {
    $form.UseWaitCursor = $true
    $status.ForeColor = [System.Drawing.Color]::DimGray
    $status.Text = 'Applying preset...'
    $form.Refresh()
    try {
        [DisplayMode]::Set($Width, $Height)
        Start-Sleep -Milliseconds 500
        $actualScale = [DisplayScale]::Set([System.Windows.Forms.Screen]::PrimaryScreen.DeviceName, $ScalePercent)
        try { $brightnessWorked = Set-Brightness $Brightness } catch { $brightnessWorked = $false }
        try { [AudioMute]::Mute(); $muteWorked = $true } catch { $muteWorked = $false }
        Update-Current
        $brightnessText = if ($brightnessWorked) { "$Brightness% brightness" } else { 'brightness unchanged (display does not expose software control)' }
        $muteText = if ($muteWorked) { 'audio muted' } else { 'audio mute failed' }
        $status.ForeColor = if ($brightnessWorked -and $muteWorked) { [System.Drawing.Color]::DarkGreen } else { [System.Drawing.Color]::DarkOrange }
        $status.Text = "Applied: $Width x $Height, $actualScale% zoom, $brightnessText, $muteText."
    }
    catch {
        $status.ForeColor = [System.Drawing.Color]::Firebrick
        $status.Text = "Could not apply the preset: $($_.Exception.Message)"
    }
    finally {
        $form.UseWaitCursor = $false
    }
}

$fourK = New-Object System.Windows.Forms.Button
$fourK.Text = "3840 x 2400 @ 200% zoom`r`n25% brightness + mute"
$fourK.Size = New-Object System.Drawing.Size(218, 70)
$fourK.Location = New-Object System.Drawing.Point(25, 82)
$fourK.Add_Click({ Apply-Preset 3840 2400 200 25 })
$form.Controls.Add($fourK)

$low = New-Object System.Windows.Forms.Button
$low.Text = "2560 x 1600 @ 200% zoom`r`nMinimum brightness + mute"
$low.Size = New-Object System.Drawing.Size(218, 70)
$low.Location = New-Object System.Drawing.Point(257, 82)
$low.Add_Click({ Apply-Preset 2560 1600 200 0 })
$form.Controls.Add($low)

Update-Current
$status.Text = 'Both presets apply 200% zoom, adjust resolution and brightness, then force mute.'
[void]$form.ShowDialog()
