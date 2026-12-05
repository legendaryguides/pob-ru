// Runs a Lua file with PoB's own LuaJIT (runtime/lua51.dll), which understands PoB's
// "+=" dialect, so specs can run without Docker or a separately installed Lua.
//
//   dotnet run --project tools/luarun -- ../spec/System/TestFoo_spec.lua
//
// The working directory is set to src/ (like busted with .busted's directory = "src"),
// and tools/luarun/run-spec.lua loads HeadlessWrapper.lua, busted-lite.lua and the spec.

using System.Reflection;
using System.Runtime.InteropServices;

static class Lua
{
	public const int GLOBALSINDEX = -10002; // LuaJIT / Lua 5.1

	[DllImport("lua51", CallingConvention = CallingConvention.Cdecl)]
	public static extern IntPtr luaL_newstate();
	[DllImport("lua51", CallingConvention = CallingConvention.Cdecl)]
	public static extern void luaL_openlibs(IntPtr L);
	[DllImport("lua51", CallingConvention = CallingConvention.Cdecl)]
	public static extern int luaL_loadfile(IntPtr L, [MarshalAs(UnmanagedType.LPUTF8Str)] string path);
	[DllImport("lua51", CallingConvention = CallingConvention.Cdecl)]
	public static extern int lua_pcall(IntPtr L, int nargs, int nresults, int errfunc);
	[DllImport("lua51", CallingConvention = CallingConvention.Cdecl)]
	public static extern IntPtr lua_tolstring(IntPtr L, int index, out UIntPtr len);
	[DllImport("lua51", CallingConvention = CallingConvention.Cdecl)]
	public static extern void lua_pushstring(IntPtr L, [MarshalAs(UnmanagedType.LPUTF8Str)] string s);
	[DllImport("lua51", CallingConvention = CallingConvention.Cdecl)]
	public static extern void lua_setfield(IntPtr L, int index, [MarshalAs(UnmanagedType.LPUTF8Str)] string key);

	public static string ToString(IntPtr L, int index)
	{
		var ptr = lua_tolstring(L, index, out var len);
		return ptr == IntPtr.Zero ? "(non-string error)" : Marshal.PtrToStringUTF8(ptr, (int)len) ?? "";
	}

	public static void SetGlobal(IntPtr L, string name, string value)
	{
		lua_pushstring(L, value);
		lua_setfield(L, GLOBALSINDEX, name);
	}
}

static class Program
{
	static int Main(string[] args)
	{
		if (args.Length < 1)
		{
			Console.Error.WriteLine("Usage: luarun <spec or Lua file, relative to src/> [more files]");
			return 2;
		}
		string? root = FindRepoRoot(AppContext.BaseDirectory) ?? FindRepoRoot(Environment.CurrentDirectory);
		if (root == null)
		{
			Console.Error.WriteLine("Cannot find the repository root (src/HeadlessWrapper.lua)");
			return 2;
		}
		string runtimeDir = Path.Combine(root, "runtime");
		NativeLibrary.SetDllImportResolver(Assembly.GetExecutingAssembly(), (name, _, _) =>
			name == "lua51" ? NativeLibrary.Load(Path.Combine(runtimeDir, "lua51.dll")) : IntPtr.Zero);

		// Spec paths are given relative to src/, as with busted
		Environment.CurrentDirectory = Path.Combine(root, "src");

		IntPtr L = Lua.luaL_newstate();
		Lua.luaL_openlibs(L);
		Lua.SetGlobal(L, "LUARUN_DIR", Path.Combine(root, "tools", "luarun").Replace('\\', '/'));
		Lua.SetGlobal(L, "LUARUN_RUNTIME", runtimeDir.Replace('\\', '/'));
		Lua.SetGlobal(L, "LUARUN_FILES", string.Join("\n", args));

		string runner = Path.Combine(root, "tools", "luarun", "run-spec.lua");
		if (Lua.luaL_loadfile(L, runner) != 0 || Lua.lua_pcall(L, 0, 0, 0) != 0)
		{
			Console.Error.WriteLine(Lua.ToString(L, -1));
			return 1;
		}
		// run-spec.lua calls os.exit with the result; reaching here means it did not
		return 0;
	}

	static string? FindRepoRoot(string start)
	{
		for (var dir = new DirectoryInfo(start); dir != null; dir = dir.Parent)
		{
			if (File.Exists(Path.Combine(dir.FullName, "src", "HeadlessWrapper.lua")))
				return dir.FullName;
		}
		return null;
	}
}
