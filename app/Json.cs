using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace Sept734
{
    // JSON minimal (lecture et écriture), clés gardées dans l'ordre : packs.json, parametres.json, installe.json...
    // Objet = JObj, tableau = List<object>, nombres = double (ou long s'ils sont entiers), texte, booléen, null.
    public sealed class JObj : IEnumerable<KeyValuePair<string, object>>
    {
        readonly List<string> ordre = new List<string>();
        readonly Dictionary<string, object> valeurs = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);

        public object this[string cle]
        {
            get { return cle != null && valeurs.TryGetValue(cle, out var v) ? v : null; }
            set
            {
                if (!valeurs.ContainsKey(cle)) ordre.Add(cle);
                valeurs[cle] = value;
            }
        }

        public bool Has(string cle) => valeurs.ContainsKey(cle);
        public void Remove(string cle) { if (valeurs.Remove(cle)) ordre.RemoveAll(k => string.Equals(k, cle, StringComparison.OrdinalIgnoreCase)); }
        public IEnumerable<string> Keys => ordre;
        public int Count => ordre.Count;

        // Valeur en texte, comme [string]$x.cle en PowerShell (absent -> "")
        public string S(string cle) => Json.Texte(this[cle]);
        public bool B(string cle) => Json.Vrai(this[cle]);
        public JObj O(string cle) => this[cle] as JObj;
        public List<object> A(string cle) => Json.Liste(this[cle]);
        public IEnumerable<JObj> Objets(string cle) => A(cle).OfType<JObj>();
        public double N(string cle) => Json.Nombre(this[cle]);

        public JObj Copie() => (JObj)Json.Parse(Json.Ecrire(this));

        public IEnumerator<KeyValuePair<string, object>> GetEnumerator()
        {
            foreach (var k in ordre) yield return new KeyValuePair<string, object>(k, valeurs[k]);
        }
        IEnumerator IEnumerable.GetEnumerator() => GetEnumerator();
    }

    public static class Json
    {
        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

        public static string Texte(object v)
        {
            if (v == null) return "";
            if (v is string s) return s;
            if (v is bool b) return b ? "True" : "False";
            if (v is double d) return d.ToString("R", Inv);
            if (v is long l) return l.ToString(Inv);
            if (v is IFormattable f) return f.ToString(null, Inv);
            return v.ToString();
        }

        // Vérité « à la PowerShell » : null, "", 0, false, liste vide -> faux
        public static bool Vrai(object v)
        {
            if (v == null) return false;
            if (v is bool b) return b;
            if (v is string s) return s.Length > 0;
            if (v is double d) return d != 0;
            if (v is long l) return l != 0;
            if (v is int i) return i != 0;
            if (v is ICollection c) return c.Count > 0;
            return true;
        }

        public static double Nombre(object v)
        {
            if (v is double d) return d;
            if (v is long l) return l;
            if (v is int i) return i;
            if (v is string s && double.TryParse(s, NumberStyles.Float, Inv, out var x)) return x;
            if (v is bool b) return b ? 1 : 0;
            return 0;
        }

        public static List<object> Liste(object v)
        {
            if (v == null) return new List<object>();
            if (v is List<object> l) return l;
            if (v is string) return new List<object> { v };
            if (v is IEnumerable e && !(v is JObj)) return e.Cast<object>().ToList();
            return new List<object> { v };
        }

        // ---- Lecture
        public static object Parse(string texte)
        {
            if (texte == null) throw new FormatException("JSON vide");
            int i = 0;
            if (texte.Length > 0 && texte[0] == '﻿') i = 1;
            var v = Valeur(texte, ref i);
            Blancs(texte, ref i);
            if (i < texte.Length) throw new FormatException("JSON invalide (caractères en trop)");
            return v;
        }

        public static JObj ParseObj(string texte) => Parse(texte) as JObj ?? throw new FormatException("JSON : objet attendu");

        static void Blancs(string t, ref int i) { while (i < t.Length && char.IsWhiteSpace(t[i])) i++; }

        static object Valeur(string t, ref int i)
        {
            Blancs(t, ref i);
            if (i >= t.Length) throw new FormatException("JSON incomplet");
            char c = t[i];
            if (c == '{')
            {
                var o = new JObj(); i++;
                Blancs(t, ref i);
                if (i < t.Length && t[i] == '}') { i++; return o; }
                while (true)
                {
                    Blancs(t, ref i);
                    if (i >= t.Length || t[i] != '"') throw new FormatException("JSON : clé attendue");
                    string cle = Chaine(t, ref i);
                    Blancs(t, ref i);
                    if (i >= t.Length || t[i] != ':') throw new FormatException("JSON : « : » attendu");
                    i++;
                    o[cle] = Valeur(t, ref i);
                    Blancs(t, ref i);
                    if (i < t.Length && t[i] == ',') { i++; continue; }
                    if (i < t.Length && t[i] == '}') { i++; return o; }
                    throw new FormatException("JSON : « } » attendu");
                }
            }
            if (c == '[')
            {
                var l = new List<object>(); i++;
                Blancs(t, ref i);
                if (i < t.Length && t[i] == ']') { i++; return l; }
                while (true)
                {
                    l.Add(Valeur(t, ref i));
                    Blancs(t, ref i);
                    if (i < t.Length && t[i] == ',') { i++; continue; }
                    if (i < t.Length && t[i] == ']') { i++; return l; }
                    throw new FormatException("JSON : « ] » attendu");
                }
            }
            if (c == '"') return Chaine(t, ref i);
            if (string.CompareOrdinal(t, i, "true", 0, 4) == 0) { i += 4; return true; }
            if (string.CompareOrdinal(t, i, "false", 0, 5) == 0) { i += 5; return false; }
            if (string.CompareOrdinal(t, i, "null", 0, 4) == 0) { i += 4; return null; }
            int d = i;
            while (i < t.Length && "+-0123456789.eE".IndexOf(t[i]) >= 0) i++;
            if (d == i) throw new FormatException("JSON : valeur inattendue");
            string n = t.Substring(d, i - d);
            if (n.IndexOfAny(new[] { '.', 'e', 'E' }) < 0 && long.TryParse(n, NumberStyles.Integer, Inv, out var lg)) return lg;
            return double.Parse(n, NumberStyles.Float, Inv);
        }

        static string Chaine(string t, ref int i)
        {
            var sb = new StringBuilder(); i++;
            while (i < t.Length)
            {
                char c = t[i++];
                if (c == '"') return sb.ToString();
                if (c != '\\') { sb.Append(c); continue; }
                if (i >= t.Length) break;
                char e = t[i++];
                switch (e)
                {
                    case 'n': sb.Append('\n'); break;
                    case 'r': sb.Append('\r'); break;
                    case 't': sb.Append('\t'); break;
                    case 'b': sb.Append('\b'); break;
                    case 'f': sb.Append('\f'); break;
                    case 'u': sb.Append((char)Convert.ToInt32(t.Substring(i, 4), 16)); i += 4; break;
                    default: sb.Append(e); break;
                }
            }
            throw new FormatException("JSON : texte non terminé");
        }

        // ---- Écriture (indentée, lisible)
        public static string Ecrire(object v, bool indente = true)
        {
            var sb = new StringBuilder();
            Ecrire(sb, v, indente, 0);
            return sb.ToString();
        }

        static void Ecrire(StringBuilder sb, object v, bool ind, int niveau)
        {
            string nl = ind ? "\r\n" : "", pad = ind ? new string(' ', (niveau + 1) * 2) : "", fin = ind ? new string(' ', niveau * 2) : "";
            switch (v)
            {
                case null: sb.Append("null"); return;
                case bool b: sb.Append(b ? "true" : "false"); return;
                case string s: Chaine(sb, s); return;
                case double d: sb.Append(d.ToString("R", Inv)); return;
                case float f: sb.Append(((double)f).ToString("R", Inv)); return;
                case long l: sb.Append(l.ToString(Inv)); return;
                case int n: sb.Append(n.ToString(Inv)); return;
                case JObj o:
                    if (o.Count == 0) { sb.Append("{}"); return; }
                    sb.Append('{').Append(nl);
                    bool premier = true;
                    foreach (var kv in o)
                    {
                        if (!premier) sb.Append(',').Append(nl);
                        premier = false;
                        sb.Append(pad); Chaine(sb, kv.Key); sb.Append(ind ? ": " : ":");
                        Ecrire(sb, kv.Value, ind, niveau + 1);
                    }
                    sb.Append(nl).Append(fin).Append('}');
                    return;
                case IDictionary<string, object> dico:
                    var jo = new JObj(); foreach (var kv in dico) jo[kv.Key] = kv.Value;
                    Ecrire(sb, jo, ind, niveau); return;
                case IEnumerable e:
                    var liste = e.Cast<object>().ToList();
                    if (liste.Count == 0) { sb.Append("[]"); return; }
                    sb.Append('[').Append(nl);
                    for (int k = 0; k < liste.Count; k++)
                    {
                        if (k > 0) sb.Append(',').Append(nl);
                        sb.Append(pad); Ecrire(sb, liste[k], ind, niveau + 1);
                    }
                    sb.Append(nl).Append(fin).Append(']');
                    return;
                default: Chaine(sb, Texte(v)); return;
            }
        }

        static void Chaine(StringBuilder sb, string s)
        {
            sb.Append('"');
            foreach (char c in s)
            {
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 0x20) sb.Append("\\u").Append(((int)c).ToString("x4"));
                        else sb.Append(c);
                        break;
                }
            }
            sb.Append('"');
        }
    }
}
