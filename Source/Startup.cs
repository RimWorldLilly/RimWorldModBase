using Verse;

namespace Lilly.MyMod
{
    // Runs after ModUI has loaded the mod settings.
    [StaticConstructorOnStartup]
    public class Startup
    {
        static Startup()
        {
            MyLog.Start("Mod startup");

            Patch.OnPatch();

            MyLog.End("Mod startup");
        }
    }
}
