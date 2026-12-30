// Steamworks ISteamUGC로 창작마당 필요항목(dependency)을 조회/추가하는 도우미.
// 사용법:
//   WorkshopDeps check   : workshop_desired.txt의 부모 항목들의 현재 필요항목을
//                          조회해 workshop_current.txt에 쓴다.
//   WorkshopDeps apply   : 현재 필요항목과 비교해 빠진 것만 AddDependency로 추가한다.
//                          실행 전 YES 확인이 필요하다.
// workshop_desired.txt 형식: 한 줄에 "부모id 자식id" (원하는 필요항목 쌍)
// Steam 클라이언트에 로그인된 상태여야 하고, steam_appid.txt(294100)와
// steam_api64.dll이 실행 파일 옆에 있어야 한다 (bat이 준비한다).
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;

internal static class Steam
{
    private static IntPtr lib;
    private static IntPtr ugc;
    private static IntPtr utils;

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate int InitFlatDelegate(IntPtr errMsg);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate bool InitDelegate();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void VoidDelegate();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate IntPtr AccessorDelegate();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate ulong CreateQueryDelegate(IntPtr self, ulong[] ids, uint count);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate bool SetReturnChildrenDelegate(IntPtr self, ulong handle, bool value);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate ulong SendQueryDelegate(IntPtr self, ulong handle);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate bool GetChildrenDelegate(IntPtr self, ulong handle, uint index, ulong[] children, uint max);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate bool ReleaseQueryDelegate(IntPtr self, ulong handle);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate ulong AddDependencyDelegate(IntPtr self, ulong parent, ulong child);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate bool IsCallCompletedDelegate(IntPtr self, ulong call, out bool failed);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate bool GetCallResultDelegate(IntPtr self, ulong call, IntPtr callback, int size, int callbackId, out bool failed);

    private static VoidDelegate runCallbacks;
    private static VoidDelegate shutdown;
    private static CreateQueryDelegate createQuery;
    private static SetReturnChildrenDelegate setReturnChildren;
    private static SendQueryDelegate sendQuery;
    private static GetChildrenDelegate getChildren;
    private static ReleaseQueryDelegate releaseQuery;
    private static AddDependencyDelegate addDependency;
    private static IsCallCompletedDelegate isCallCompleted;
    private static GetCallResultDelegate getCallResult;

    private static T Get<T>(string name) where T : Delegate
    {
        if (!NativeLibrary.TryGetExport(lib, name, out IntPtr ptr))
            throw new InvalidOperationException($"steam_api64.dll에 {name} 함수가 없습니다.");
        return Marshal.GetDelegateForFunctionPointer<T>(ptr);
    }

    private static bool TryGet<T>(string name, out T fn) where T : Delegate
    {
        fn = null;
        if (!NativeLibrary.TryGetExport(lib, name, out IntPtr ptr))
            return false;
        fn = Marshal.GetDelegateForFunctionPointer<T>(ptr);
        return true;
    }

    public static void Init()
    {
        string dllPath = Path.Combine(AppContext.BaseDirectory, "steam_api64.dll");
        lib = NativeLibrary.Load(dllPath);

        bool ok = false;
        if (TryGet<InitFlatDelegate>("SteamAPI_InitFlat", out var initFlat))
        {
            IntPtr err = Marshal.AllocHGlobal(1024);
            try
            {
                Marshal.WriteByte(err, 0);
                int result = initFlat(err);
                ok = result == 0;
                if (!ok)
                    Console.WriteLine("SteamAPI_InitFlat 실패: " +
                        Marshal.PtrToStringAnsi(err));
            }
            finally { Marshal.FreeHGlobal(err); }
        }
        else if (TryGet<InitDelegate>("SteamAPI_Init", out var init))
        {
            ok = init();
        }
        if (!ok)
            throw new InvalidOperationException(
                "Steam 초기화에 실패했습니다. Steam 클라이언트가 실행 중이고 로그인되어 있는지 확인하세요.");

        runCallbacks = Get<VoidDelegate>("SteamAPI_RunCallbacks");
        TryGet<VoidDelegate>("SteamAPI_Shutdown", out shutdown);

        foreach (string v in new[] { "v023", "v022", "v021", "v020", "v019", "v018", "v017", "v016", "v015" })
        {
            if (TryGet<AccessorDelegate>($"SteamAPI_SteamUGC_{v}", out var accessor))
            {
                ugc = accessor();
                Console.WriteLine($"SteamUGC 인터페이스 {v}");
                break;
            }
        }
        foreach (string v in new[] { "v013", "v012", "v011", "v010", "v009", "v008" })
        {
            if (TryGet<AccessorDelegate>($"SteamAPI_SteamUtils_{v}", out var accessor))
            {
                utils = accessor();
                break;
            }
        }
        if (ugc == IntPtr.Zero || utils == IntPtr.Zero)
            throw new InvalidOperationException("SteamUGC/SteamUtils 인터페이스를 찾지 못했습니다.");

        createQuery = Get<CreateQueryDelegate>("SteamAPI_ISteamUGC_CreateQueryUGCDetailsRequest");
        setReturnChildren = Get<SetReturnChildrenDelegate>("SteamAPI_ISteamUGC_SetReturnChildren");
        sendQuery = Get<SendQueryDelegate>("SteamAPI_ISteamUGC_SendQueryUGCRequest");
        getChildren = Get<GetChildrenDelegate>("SteamAPI_ISteamUGC_GetQueryUGCChildren");
        releaseQuery = Get<ReleaseQueryDelegate>("SteamAPI_ISteamUGC_ReleaseQueryUGCRequest");
        addDependency = Get<AddDependencyDelegate>("SteamAPI_ISteamUGC_AddDependency");
        isCallCompleted = Get<IsCallCompletedDelegate>("SteamAPI_ISteamUtils_IsAPICallCompleted");
        getCallResult = Get<GetCallResultDelegate>("SteamAPI_ISteamUtils_GetAPICallResult");
    }

    public static void Shutdown() => shutdown?.Invoke();

    // 비동기 호출 완료까지 콜백을 돌리며 기다린다. 실패하면 예외.
    private static byte[] WaitCall(ulong call, int callbackId, int size, string what)
    {
        var deadline = DateTime.UtcNow.AddSeconds(60);
        while (DateTime.UtcNow < deadline)
        {
            runCallbacks();
            if (isCallCompleted(utils, call, out bool failed))
            {
                if (failed)
                    throw new InvalidOperationException($"{what}: Steam 호출 실패");
                IntPtr buffer = Marshal.AllocHGlobal(size);
                try
                {
                    for (int i = 0; i < size; i++) Marshal.WriteByte(buffer, i, 0);
                    if (!getCallResult(utils, call, buffer, size, callbackId, out failed) || failed)
                        throw new InvalidOperationException($"{what}: 결과 읽기 실패");
                    var bytes = new byte[size];
                    Marshal.Copy(buffer, bytes, 0, size);
                    return bytes;
                }
                finally { Marshal.FreeHGlobal(buffer); }
            }
            Thread.Sleep(50);
        }
        throw new TimeoutException($"{what}: 60초 안에 응답이 없습니다.");
    }

    // 부모 항목들의 현재 필요항목(child) 목록을 조회한다.
    public static Dictionary<ulong, List<ulong>> QueryChildren(List<ulong> parents)
    {
        var result = new Dictionary<ulong, List<ulong>>();
        const int batchSize = 25;
        for (int start = 0; start < parents.Count; start += batchSize)
        {
            ulong[] batch = parents.Skip(start).Take(batchSize).ToArray();
            ulong handle = createQuery(ugc, batch, (uint)batch.Length);
            if (handle == ulong.MaxValue)
                throw new InvalidOperationException("UGC 쿼리 생성 실패");
            try
            {
                setReturnChildren(ugc, handle, true);
                ulong call = sendQuery(ugc, handle);
                // SteamUGCQueryCompleted_t (3401): handle u64, result i32,
                // numReturned u32, totalMatching u32, cached bool
                byte[] completed = WaitCall(call, 3401, 24, "필요항목 조회");
                int eresult = BitConverter.ToInt32(completed, 8);
                if (eresult != 1)
                    throw new InvalidOperationException($"필요항목 조회 EResult={eresult}");
                for (uint i = 0; i < batch.Length; i++)
                {
                    var children = new ulong[100];
                    for (int j = 0; j < children.Length; j++)
                        children[j] = ulong.MaxValue;
                    var list = new List<ulong>();
                    if (getChildren(ugc, handle, i, children, (uint)children.Length))
                    {
                        foreach (ulong child in children)
                        {
                            if (child == ulong.MaxValue || child == 0) break;
                            list.Add(child);
                        }
                    }
                    result[batch[i]] = list;
                }
            }
            finally
            {
                releaseQuery(ugc, handle);
            }
        }
        return result;
    }

    // 필요항목 하나를 추가한다. 성공하면 true.
    public static bool AddDependency(ulong parent, ulong child)
    {
        ulong call = addDependency(ugc, parent, child);
        // AddUGCDependencyResult_t (3412): result i32, pad, parent u64, child u64
        byte[] bytes = WaitCall(call, 3412, 24, $"필요항목 추가 {parent} -> {child}");
        int eresult = BitConverter.ToInt32(bytes, 0);
        if (eresult != 1)
            Console.WriteLine($"  실패 EResult={eresult}: {parent} -> {child}");
        return eresult == 1;
    }
}

internal static class Program
{
    private static List<(ulong parent, ulong child)> ReadDesired(string path)
    {
        var pairs = new List<(ulong, ulong)>();
        foreach (string line in File.ReadAllLines(path))
        {
            string[] parts = line.Split(new[] { ' ', '\t', ',' },
                StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length >= 2 &&
                ulong.TryParse(parts[0], out ulong parent) &&
                ulong.TryParse(parts[1], out ulong child))
                pairs.Add((parent, child));
        }
        return pairs;
    }

    private static int Main(string[] args)
    {
        Console.OutputEncoding = System.Text.Encoding.UTF8;
        string mode = args.Length > 0 ? args[0] : "check";
        string dir = AppContext.BaseDirectory;
        // desired/current 파일은 exe 옆이 아니라 작업 폴더(tools)에서 찾는다.
        string desiredPath = File.Exists("workshop_desired.txt")
            ? "workshop_desired.txt"
            : Path.Combine(dir, "workshop_desired.txt");
        if (!File.Exists(desiredPath))
        {
            Console.WriteLine("workshop_desired.txt가 없습니다. " +
                "check_mod_dependencies.bat를 먼저 실행하세요.");
            return 1;
        }
        var pairs = ReadDesired(desiredPath);
        var parents = pairs.Select(p => p.parent).Distinct().ToList();
        Console.WriteLine($"원하는 필요항목 {pairs.Count}쌍, 부모 항목 {parents.Count}개");

        Steam.Init();
        try
        {
            var current = Steam.QueryChildren(parents);
            string currentPath = Path.Combine(
                Path.GetDirectoryName(Path.GetFullPath(desiredPath)),
                "workshop_current.txt");
            File.WriteAllLines(currentPath, current
                .OrderBy(kv => kv.Key)
                .Select(kv => $"{kv.Key}: {string.Join(",", kv.Value)}"));
            Console.WriteLine($"현재 필요항목을 {currentPath}에 썼습니다.");

            var missing = pairs
                .Where(p => !current.TryGetValue(p.parent, out var list) ||
                            !list.Contains(p.child))
                .ToList();
            Console.WriteLine($"빠진 필요항목 {missing.Count}쌍:");
            foreach (var (parent, child) in missing)
                Console.WriteLine($"  {parent} -> {child}");

            if (mode != "apply")
            {
                Console.WriteLine("조회만 했습니다. 추가하려면 apply 모드로 실행하세요.");
                return 0;
            }
            if (missing.Count == 0)
            {
                Console.WriteLine("추가할 필요항목이 없습니다.");
                return 0;
            }
            Console.Write("위 필요항목을 창작마당에 추가합니다. 계속하려면 YES 입력: ");
            if (Console.ReadLine()?.Trim() != "YES")
            {
                Console.WriteLine("취소했습니다.");
                return 0;
            }
            int okCount = 0;
            foreach (var (parent, child) in missing)
            {
                Console.WriteLine($"추가 중: {parent} -> {child}");
                if (Steam.AddDependency(parent, child))
                    okCount++;
                Thread.Sleep(300);
            }
            Console.WriteLine($"추가 완료 {okCount}/{missing.Count}쌍");

            // 추가 후 다시 조회해 검증하고 current 파일을 갱신한다.
            var after = Steam.QueryChildren(parents);
            File.WriteAllLines(currentPath, after
                .OrderBy(kv => kv.Key)
                .Select(kv => $"{kv.Key}: {string.Join(",", kv.Value)}"));
            var stillMissing = pairs
                .Where(p => !after.TryGetValue(p.parent, out var list) ||
                            !list.Contains(p.child))
                .ToList();
            Console.WriteLine(stillMissing.Count == 0
                ? "검증: 원하는 필요항목이 전부 등록되어 있습니다."
                : $"검증: 아직 {stillMissing.Count}쌍이 빠져 있습니다.");
            foreach (var (parent, child) in stillMissing)
                Console.WriteLine($"  빠짐: {parent} -> {child}");
            return stillMissing.Count == 0 ? 0 : 2;
        }
        finally
        {
            Steam.Shutdown();
        }
    }
}
