// Identité de 7734 dans la barre des tâches.
// Sans cela, la fenêtre (affichée par PowerShell) est regroupée sous l'icône de PowerShell.
using System;
using System.Runtime.InteropServices;

public static class BarreDesTaches
{
    [DllImport("shell32.dll", PreserveSig = false)]
    static extern void SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);

    [DllImport("shell32.dll")]
    static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid iid, [Out, MarshalAs(UnmanagedType.Interface)] out IPropertyStore ps);

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        void GetCount(out uint c);
        void GetAt(uint i, out ClePropriete k);
        void GetValue(ref ClePropriete k, out ValeurPropriete v);
        void SetValue(ref ClePropriete k, ref ValeurPropriete v);
        void Commit();
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    struct ClePropriete
    {
        public Guid fmtid; public uint pid;
        public ClePropriete(Guid g, uint p) { fmtid = g; pid = p; }
    }

    [StructLayout(LayoutKind.Explicit)]
    struct ValeurPropriete
    {
        [FieldOffset(0)] public ushort vt;
        [FieldOffset(8)] public IntPtr p;
        [FieldOffset(8)] public long remplissage;
        [FieldOffset(16)] public long remplissage2;   // PROPVARIANT fait 24 octets en 64 bits
    }

    // Propriétés System.AppUserModel.* (propkey.h)
    static readonly Guid AppUserModel = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
    const uint RelaunchCommand = 2, RelaunchIconResource = 3, RelaunchDisplayNameResource = 4, ID = 5;

    // À appeler avant la création de la fenêtre : regroupe la fenêtre sous l'identité de 7734
    public static void DefinirIdentite(string id)
    {
        SetCurrentProcessExplicitAppUserModelID(id);
    }

    // Une fois la fenêtre créée : icône et commande utilisées si l'utilisateur épingle l'application
    public static void ConfigurerFenetre(IntPtr hwnd, string id, string exe, string nom)
    {
        Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
        IPropertyStore ps;
        if (SHGetPropertyStoreForWindow(hwnd, ref iid, out ps) != 0 || ps == null) return;
        try
        {
            if (!string.IsNullOrEmpty(exe))
            {
                Definir(ps, RelaunchCommand, "\"" + exe + "\"");
                Definir(ps, RelaunchIconResource, exe + ",0");
                Definir(ps, RelaunchDisplayNameResource, nom);
            }
            Definir(ps, ID, id);   // l'identifiant en dernier
            ps.Commit();
        }
        finally { Marshal.ReleaseComObject(ps); }
    }

    [DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribut, ref int valeur, int taille);

    // Coins arrondis et barre de titre sombre dessinés par Windows 11 (DWMWA_WINDOW_CORNER_PREFERENCE = 33,
    // DWMWA_USE_IMMERSIVE_DARK_MODE = 20). Sans effet sur Windows 10, qui garde des coins droits.
    public static void ArrondirFenetre(IntPtr hwnd)
    {
        int rond = 2;   // DWMWCP_ROUND
        DwmSetWindowAttribute(hwnd, 33, ref rond, sizeof(int));
        int sombre = 1;
        DwmSetWindowAttribute(hwnd, 20, ref sombre, sizeof(int));
    }

    static void Definir(IPropertyStore ps, uint pid, string valeur)
    {
        ClePropriete k = new ClePropriete(AppUserModel, pid);
        ValeurPropriete v = new ValeurPropriete();
        v.vt = 31;   // VT_LPWSTR
        v.p = Marshal.StringToCoTaskMemUni(valeur);
        try { ps.SetValue(ref k, ref v); }
        finally { Marshal.FreeCoTaskMem(v.p); }
    }
}
