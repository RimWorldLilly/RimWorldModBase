using Verse;
using UnityEngine;

namespace Lilly.MyMod
{
    public class ModUI : Mod
    {
        public static ModUI self;
        public static Settings settings;

        private Vector2 scrollPosition;
        private string tmp;

        public ModUI(ModContentPack content) : base(content)
        {
            self = this;

            // Connect Debug output to the current mod setting.
            // The provider reads the value on every Debug call.
            MyLog.DebugEnabledProvider = () => Settings.onDebug;

            MyLog.Start("Mod settings initialization");
            settings = GetSettings<Settings>();
            MyLog.End("Mod settings initialization");
        }

        public override void DoSettingsWindowContents(Rect inRect)
        {
            base.DoSettingsWindowContents(inRect);

            var rect = new Rect(0, 0, inRect.width - 16, 1000);

            Widgets.BeginScrollView(inRect, ref scrollPosition, rect);

            Listing_Standard listing = new Listing_Standard();

            listing.Begin(rect);

            listing.GapLine();

            // ---------

            listing.CheckboxLabeled("Debug", ref Settings.onDebug);
            listing.CheckboxLabeled("on Patch", ref Settings.onPatch);
            //TextFieldNumeric<int>(listing, ref Settings.);

            // ---------

            listing.GapLine();

            listing.End();

            Widgets.EndScrollView();
        }

        public override string SettingsCategory()
        {
            return "모드".Translate();
        }

        public void TextFieldNumeric<T>(
            Listing_Standard listing,
            ref T num,
            string label = "",
            string tipSignal = "") where T : struct
        {
            listing.Label(label.Translate(), tipSignal: tipSignal.Translate());
            tmp = num.ToString();
            listing.TextFieldNumeric<T>(ref num, ref tmp);
        }
    }
}
