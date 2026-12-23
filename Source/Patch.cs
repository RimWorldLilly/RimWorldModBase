using HarmonyLib;
using System;
using Verse;

namespace Lilly.MyMod
{
    public static class Patch
    {
        public static HarmonyX harmony = null;
        public static string harmonyId = "Lilly.";

        public static void OnPatch(bool repatch = false)
        {
            if (repatch || !Settings.onPatch)
            {
                Unpatch();
            }

            if (harmony != null || !Settings.onPatch) return;

            harmony = new HarmonyX(harmonyId);
            MyLog.Start("Harmony patching");

            try
            {
                harmony.PatchAll();
                MyLog.Success("Harmony patches applied");
            }
            catch (Exception e)
            {
                MyLog.Failure("Harmony patching failed");
                MyLog.Error(e);
            }
        }

        public static void Unpatch()
        {
            if (harmony == null) return;

            MyLog.Debug("Removing Harmony patches");
            harmony.UnpatchSelf();
            harmony = null;
            MyLog.Success("Harmony patches removed");
        }

        //[HarmonyPatch(typeof(CompGravshipThruster), "IsBlocked")]
        //[HarmonyPrefix]
        //public static bool CompGravshipThruster_IsBlocked_Patch(__instance,ref __result)
        //{
        //    return true;
        //}
    }
}
