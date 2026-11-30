using System;
using System.Runtime.InteropServices;

namespace PowerAdbConsole
{
    public static class NativeMethods
    {
        private const int StdOutputHandle = -11;
        private const uint ProcessedOutput = 0x0001;
        private const uint VirtualTerminalProcessing = 0x0004;

        [DllImport("kernel32.dll")]
        private static extern IntPtr GetStdHandle(int nStdHandle);

        [DllImport("kernel32.dll")]
        private static extern bool GetConsoleMode(IntPtr handle, out uint mode);

        [DllImport("kernel32.dll")]
        private static extern bool SetConsoleMode(IntPtr handle, uint mode);

        public static void EnsureAnsiOutput()
        {
            IntPtr handle = GetStdHandle(StdOutputHandle);
            uint mode;
            if (!GetConsoleMode(handle, out mode))
                return;

            uint enabledMode = mode | ProcessedOutput | VirtualTerminalProcessing;
            if (enabledMode != mode)
                SetConsoleMode(handle, enabledMode);
        }
    }
}
