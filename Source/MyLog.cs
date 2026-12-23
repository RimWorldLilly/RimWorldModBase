using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.CompilerServices;
using Verse;

namespace Lilly
{
    /// <summary>
    /// Controls which parts of a log prefix are displayed.
    /// Values can be combined with the bitwise OR operator.
    /// </summary>
    [Flags]
    public enum LogDisplay
    {
        None = 0,
        ModName = 1,
        SourceLocation = 2,
        Colors = 4,
        All = ModName | SourceLocation | Colors
    }

    /// <summary>
    /// Shared logging example for RimWorld mods.
    /// Uses Verse.Log so it remains compatible with the vanilla log and
    /// can be captured by RimLogging when its capture backend is active.
    /// </summary>
    public static class MyLog
    {
        private const string ModNameColor = "9B59B6FF";
        private const string ClassNameColor = "00FF00FF";
        private const string MemberNameColor = "FF8000FF";
        private const string LineNumberColor = "00FFFFFF";

        private const string DebugColor = "85C1E9FF";
        private const string WarningColor = "F1C40FFF";
        private const string ErrorColor = "FF6B6BFF";
        private const string SuccessColor = "1ABC9CFF";
        private const string FailureColor = "FF5733FF";
        private const string StartEndColor = "138FE8FF";

        private static readonly string _assemblyName =
            typeof(MyLog).Assembly.GetName().Name ?? "UnknownMod";

        /// <summary>
        /// Mod assembly name used in the log prefix.
        /// MyLog is intended to be included in the mod assembly, not compiled
        /// into a separate shared logging assembly.
        /// </summary>
        public static string AssemblyName => _assemblyName;

        /// <summary>
        /// Optional callback used to read the mod's current debug setting.
        /// When no callback is assigned, Debug messages are enabled.
        /// </summary>
        public static Func<bool> DebugEnabledProvider { get; set; }

        // Default display rules. Each can be overridden per call with display:.
        public static LogDisplay DebugDisplay { get; set; } =
            LogDisplay.ModName | LogDisplay.SourceLocation | LogDisplay.Colors;

        public static LogDisplay MessageDisplay { get; set; } =
            LogDisplay.ModName | LogDisplay.Colors;

        public static LogDisplay WarningDisplay { get; set; } =
            LogDisplay.ModName | LogDisplay.SourceLocation | LogDisplay.Colors;

        public static LogDisplay ErrorDisplay { get; set; } =
            LogDisplay.ModName | LogDisplay.SourceLocation | LogDisplay.Colors;

        public static LogDisplay SuccessDisplay { get; set; } =
            LogDisplay.ModName | LogDisplay.Colors;

        public static LogDisplay FailureDisplay { get; set; } =
            LogDisplay.ModName | LogDisplay.SourceLocation | LogDisplay.Colors;

        public static LogDisplay StartEndDisplay { get; set; } =
            LogDisplay.ModName | LogDisplay.Colors;

        public static void Debug(
            string text,
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            if (!print || !IsDebugEnabled()) return;

            Write(
                OutputType.Message,
                text,
                print,
                color,
                DebugColor,
                memberName,
                filePath,
                lineNumber,
                display,
                DebugDisplay);
        }

        public static void Message(
            string text,
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Write(
                OutputType.Message,
                text,
                print,
                color,
                null,
                memberName,
                filePath,
                lineNumber,
                display,
                MessageDisplay);
        }

        public static void Warning(
            string text,
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Write(
                OutputType.Warning,
                text,
                print,
                color,
                WarningColor,
                memberName,
                filePath,
                lineNumber,
                display,
                WarningDisplay);
        }

        public static void Error(
            string text,
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Write(
                OutputType.Error,
                text,
                print,
                color,
                ErrorColor,
                memberName,
                filePath,
                lineNumber,
                display,
                ErrorDisplay);
        }

        /// <summary>
        /// Logs the complete exception text, including its stack trace.
        /// </summary>
        public static void Error(
            Exception exception,
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Error(
                exception == null ? "Exception was null." : exception.ToString(),
                print,
                color,
                memberName,
                filePath,
                lineNumber,
                display);
        }

        public static void Success(
            string text = "SUCC",
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Write(
                OutputType.Message,
                text,
                print,
                color,
                SuccessColor,
                memberName,
                filePath,
                lineNumber,
                display,
                SuccessDisplay);
        }

        public static void Failure(
            string text = "FAIL",
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Write(
                OutputType.Error,
                text,
                print,
                color,
                FailureColor,
                memberName,
                filePath,
                lineNumber,
                display,
                FailureDisplay);
        }

        public static void Start(
            string text = "ST",
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Write(
                OutputType.Message,
                text,
                print,
                color,
                StartEndColor,
                memberName,
                filePath,
                lineNumber,
                display,
                StartEndDisplay);
        }

        public static void End(
            string text = "ED",
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Write(
                OutputType.Message,
                text,
                print,
                color,
                StartEndColor,
                memberName,
                filePath,
                lineNumber,
                display,
                StartEndDisplay);
        }

        // Legacy aliases retained so existing MyLog calls continue to compile.
        public static void SUCC(
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Success("SUCC", print, color, memberName, filePath, lineNumber, display);
        }

        public static void FAIL(
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Failure("FAIL", print, color, memberName, filePath, lineNumber, display);
        }

        public static void ST(
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            Start("ST", print, color, memberName, filePath, lineNumber, display);
        }

        public static void ED(
            bool print = true,
            string color = null,
            [CallerMemberName] string memberName = "",
            [CallerFilePath] string filePath = "",
            [CallerLineNumber] int lineNumber = 0,
            LogDisplay? display = null)
        {
            End("ED", print, color, memberName, filePath, lineNumber, display);
        }

        /// <summary>
        /// Legacy formatter retained for source compatibility.
        /// New code should use the log methods and LogDisplay options.
        /// </summary>
        public static string MyText(
            string text,
            string memberName,
            int lineNumber,
            string className,
            string color = null)
        {
            string prefix =
                Colorize(AssemblyName, ModNameColor) + "." +
                Colorize(className ?? string.Empty, ClassNameColor) + "." +
                Colorize(memberName ?? string.Empty, MemberNameColor) + " " +
                Colorize(lineNumber.ToString(), LineNumberColor);

            return prefix + " - " +
                (string.IsNullOrWhiteSpace(color) ? text : Colorize(text, color));
        }

        private static bool IsDebugEnabled()
        {
            Func<bool> provider = DebugEnabledProvider;
            if (provider == null) return true;

            try
            {
                return provider();
            }
            catch
            {
                // A settings callback must not break logging or game execution.
                return false;
            }
        }

        private static void Write(
            OutputType outputType,
            string text,
            bool print,
            string customColor,
            string defaultColor,
            string memberName,
            string filePath,
            int lineNumber,
            LogDisplay? display,
            LogDisplay defaultDisplay)
        {
            if (!print) return;

            LogDisplay options = display ?? defaultDisplay;
            string formatted = FormatMessage(
                text,
                customColor,
                defaultColor,
                memberName,
                filePath,
                lineNumber,
                options);

            switch (outputType)
            {
                case OutputType.Warning:
                    Verse.Log.Warning(formatted);
                    break;

                case OutputType.Error:
                    Verse.Log.Error(formatted);
                    break;

                default:
                    Verse.Log.Message(formatted);
                    break;
            }
        }

        private static string FormatMessage(
            string text,
            string customColor,
            string defaultColor,
            string memberName,
            string filePath,
            int lineNumber,
            LogDisplay display)
        {
            bool useColors = (display & LogDisplay.Colors) != 0;
            string prefix = string.Empty;

            if ((display & LogDisplay.ModName) != 0)
            {
                string modName = "[" + AssemblyName + "]";
                prefix = useColors
                    ? Colorize(modName, ModNameColor)
                    : modName;
            }

            if ((display & LogDisplay.SourceLocation) != 0)
            {
                string sourceLocation = FormatSourceLocation(
                    memberName,
                    filePath,
                    lineNumber,
                    useColors);

                prefix = string.IsNullOrEmpty(prefix)
                    ? sourceLocation
                    : prefix + " " + sourceLocation;
            }

            string message = text ?? string.Empty;
            if (useColors)
            {
                string messageColor = string.IsNullOrWhiteSpace(customColor)
                    ? defaultColor
                    : customColor;

                message = Colorize(message, messageColor);
            }

            return string.IsNullOrEmpty(prefix)
                ? message
                : prefix + " - " + message;
        }

        private static string FormatSourceLocation(
            string memberName,
            string filePath,
            int lineNumber,
            bool useColors)
        {
            string className = GetCallerClassName();

            if (string.IsNullOrEmpty(className))
            {
                className = Path.GetFileNameWithoutExtension(filePath ?? string.Empty);
            }

            if (string.IsNullOrEmpty(className)) className = "UnknownClass";

            string member = string.IsNullOrEmpty(memberName) ? "UnknownMember" : memberName;
            string line = lineNumber > 0 ? lineNumber.ToString() : "?";

            if (!useColors)
            {
                return className + "." + member + ":" + line;
            }

            return Colorize(className, ClassNameColor) + "." +
                   Colorize(member, MemberNameColor) + ":" +
                   Colorize(line, LineNumberColor);
        }

        [MethodImpl(MethodImplOptions.NoInlining)]
        private static string GetCallerClassName()
        {
            try
            {
                StackFrame[] frames = new StackTrace(1, false).GetFrames();
                if (frames == null) return null;

                foreach (StackFrame frame in frames)
                {
                    MethodBase method = frame?.GetMethod();
                    Type declaringType = method?.DeclaringType;

                    if (declaringType == null || declaringType == typeof(MyLog))
                    {
                        continue;
                    }

                    if (declaringType.IsDefined(typeof(CompilerGeneratedAttribute), false) &&
                        declaringType.DeclaringType != null)
                    {
                        declaringType = declaringType.DeclaringType;
                    }

                    return declaringType.Name;
                }
            }
            catch
            {
                // CallerFilePath remains available as a fallback.
            }

            return null;
        }

        private static string Colorize(string text, string color)
        {
            if (string.IsNullOrWhiteSpace(color)) return text ?? string.Empty;

            string hex = color.Trim();
            if (hex.StartsWith("#", StringComparison.Ordinal))
            {
                hex = hex.Substring(1);
            }

            return "<color=#" + hex + ">" + (text ?? string.Empty) + "</color>";
        }

        private enum OutputType
        {
            Message,
            Warning,
            Error
        }
    }
}
