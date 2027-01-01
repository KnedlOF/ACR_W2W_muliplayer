// The door from the game to .NET: a small library the mod loader can open. It loads W2WNet.dll from its own folder and starts it.
// What goes wrong is written to why.txt beside it, for the log and the mod's page. UnsafeLoadFrom: Windows marks files that came with a browser, and LoadFrom refuses a marked one.
// Written in IL because C# can't offer a function to programs that aren't .NET. ilasm comes with Windows.
.assembly extern mscorlib { .publickeytoken = (B7 7A 5C 56 19 34 E0 89) .ver 4:0:0:0 }
.assembly W2WDoor { .ver 0:6:0:0 }
.module W2WDoor.dll
.corflags 0x00000000
.vtfixup [1] int64 fromunmanaged at VT_01
.data VT_01 = int64(0)

.class public abstract sealed auto ansi beforefieldinit W2W.Door extends [mscorlib]System.Object
{
  .method public static int32 modopt([mscorlib]System.Runtime.CompilerServices.CallConvCdecl) start(native int lua) cil managed
  {
    .vtentry 1 : 1
    .export [1] as start
    .maxstack 6
    .locals init (string dir, object[] args, object bad)
    .try
    {
      ldtoken W2W.Door
      call class [mscorlib]System.Type [mscorlib]System.Type::GetTypeFromHandle(valuetype [mscorlib]System.RuntimeTypeHandle)
      callvirt instance class [mscorlib]System.Reflection.Assembly [mscorlib]System.Type::get_Assembly()
      callvirt instance string [mscorlib]System.Reflection.Assembly::get_Location()
      call string [mscorlib]System.IO.Path::GetDirectoryName(string)
      stloc.0
      ldc.i4.1
      newarr [mscorlib]System.Object
      stloc.1
      ldloc.1
      ldc.i4.0
      ldloc.0
      stelem.ref
      ldloc.0
      ldstr "W2WNet.dll"
      call string [mscorlib]System.IO.Path::Combine(string, string)
      call class [mscorlib]System.Reflection.Assembly [mscorlib]System.Reflection.Assembly::UnsafeLoadFrom(string)
      ldstr "W2W.InGame"
      callvirt instance class [mscorlib]System.Type [mscorlib]System.Reflection.Assembly::GetType(string)
      ldstr "Start"
      callvirt instance class [mscorlib]System.Reflection.MethodInfo [mscorlib]System.Type::GetMethod(string)
      ldnull
      ldloc.1
      callvirt instance object [mscorlib]System.Reflection.MethodBase::Invoke(object, object[])
      pop
      leave.s DONE
    }
    catch [mscorlib]System.Object
    {
      stloc.2
      .try
      {
        ldloc.0
        ldstr "why.txt"
        call string [mscorlib]System.IO.Path::Combine(string, string)
        ldloc.2
        callvirt instance string [mscorlib]System.Object::ToString()
        call void [mscorlib]System.IO.File::WriteAllText(string, string)
        leave.s TOLD
      }
      catch [mscorlib]System.Object
      {
        pop
        leave.s TOLD
      }
      TOLD: leave.s DONE
    }
    DONE: ldc.i4.0
    ret
  }
}
