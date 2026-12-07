using System;
using System.Diagnostics;
using System.IO;
using System.IO.Pipes;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Sept734
{
    public static partial class Appli
    {
        // ---------------------------------------------------------------- Connexion Discord
        // Le navigateur passe par le serveur (OAuth Discord) puis revient sur 127.0.0.1:<port>/retour?etat=..&jeton=..
        public sealed class AttenteConnexion
        {
            public TcpListener Ecoute; public string Etat; public Task<string> Tache; public CancellationTokenSource Arret;
        }

        public static AttenteConnexion AttenteDiscord;

        public static AttenteConnexion DemarrerConnexionDiscord()
        {
            var ecoute = new TcpListener(IPAddress.Loopback, 0);
            ecoute.Start();
            int port = ((IPEndPoint)ecoute.LocalEndpoint).Port;
            // Valeur aléatoire vérifiée au retour : seul ce navigateur, lancé par cette appli, peut terminer la connexion
            var octets = new byte[16];
            using (var rng = RandomNumberGenerator.Create()) rng.GetBytes(octets);
            string etat = BitConverter.ToString(octets).Replace("-", "").ToLowerInvariant();
            var arret = new CancellationTokenSource(TimeSpan.FromMinutes(5));
            var a = new AttenteConnexion { Ecoute = ecoute, Etat = etat, Arret = arret };
            a.Tache = Task.Run(() => AttendreRetourDiscord(ecoute, etat, arret.Token));
            AttenteDiscord = a;
            Process.Start(new ProcessStartInfo(UrlServeur($"/connexion?port={port}&etat={etat}")) { UseShellExecute = true });
            return a;
        }

        public static void ArreterConnexionDiscord()
        {
            var a = AttenteDiscord;
            AttenteDiscord = null;
            if (a == null) return;
            try { a.Arret.Cancel(); } catch { }
            try { a.Ecoute.Stop(); } catch { }
        }

        static string AttendreRetourDiscord(TcpListener ecoute, string etat, CancellationToken arret)
        {
            while (!arret.IsCancellationRequested)
            {
                TcpClient client;
                try
                {
                    if (!ecoute.Pending()) { Thread.Sleep(150); continue; }
                    client = ecoute.AcceptTcpClient();
                }
                catch { return null; }
                using (client)
                {
                    try
                    {
                        client.ReceiveTimeout = 4000;
                        var flux = client.GetStream();
                        var lecteur = new StreamReader(flux, Encoding.ASCII);
                        string ligne = lecteur.ReadLine();
                        while (true) { string l = lecteur.ReadLine(); if (string.IsNullOrEmpty(l)) break; }
                        string jeton = null;
                        var m = Regex.Match(ligne ?? "", @"^GET /retour\?(\S+) HTTP");
                        if (m.Success)
                        {
                            string e = null, j = null;
                            foreach (var morceau in m.Groups[1].Value.Split('&'))
                            {
                                var kv = morceau.Split(new[] { '=' }, 2);
                                if (kv.Length != 2) continue;
                                string v = Uri.UnescapeDataString(kv[1].Replace('+', ' '));
                                if (kv[0] == "etat") e = v; else if (kv[0] == "jeton") j = v;
                            }
                            if (e == etat && !string.IsNullOrEmpty(j)) jeton = j;
                        }
                        string titre = jeton != null ? "Connecté à 7734" : "Page introuvable";
                        string texte = jeton != null ? "Tu peux fermer cet onglet et revenir sur l'application." : "";
                        string html = "<!doctype html><html lang=\"fr\"><meta charset=\"utf-8\"><title>7734</title><body style=\"margin:0;height:100vh;display:grid;place-items:center;background:#0b0b0d;color:#f5f5f7;font-family:Segoe UI,sans-serif\"><div style=\"text-align:center\"><h1 style=\"font-size:22px\">" + titre + "</h1><p style=\"color:#98989f\">" + texte + "</p></div></body></html>";
                        byte[] corps = Encoding.UTF8.GetBytes(html);
                        byte[] entete = Encoding.ASCII.GetBytes($"HTTP/1.1 {(jeton != null ? "200 OK" : "404 Not Found")}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {corps.Length}\r\nConnection: close\r\n\r\n");
                        flux.Write(entete, 0, entete.Length); flux.Write(corps, 0, corps.Length); flux.Flush();
                        if (jeton != null) return jeton;
                    }
                    catch { }
                }
            }
            return null;
        }

        // Lit l'identité dans le jeton (la signature est vérifiée par le serveur à chaque requête)
        public static void EnregistrerJetonDiscord(string jeton)
        {
            string corps = jeton.Split('.')[0].Replace('-', '+').Replace('_', '/');
            corps += new string('=', (4 - corps.Length % 4) % 4);
            var id = Json.ParseObj(Encoding.UTF8.GetString(Convert.FromBase64String(corps)));
            SetParametre("discord_jeton", jeton);
            SetParametre("discord_id", id.S("id"));
            SetParametre("discord_nom", id.S("nom"));
            SetParametre("discord_avatar", id.S("av"));
        }

        // ---------------------------------------------------------------- Statut Discord (Rich Presence)
        // Protocole IPC local du client Discord : tube \\.\pipe\discord-ipc-N, trames [opcode int32][longueur int32][JSON].
        // Opcode 0 = poignée de main { v: 1, client_id }, 1 = commande (SET_ACTIVITY).
        // Identifiant de l'application Discord : « discord_client_id » dans packs.json, sinon lu une fois dans la
        // redirection de /connexion du serveur (il y figure déjà en clair), puis gardé dans les paramètres.
        static NamedPipeClientStream tubeDiscord;
        static readonly object verrouStatut = new object();
        static string dernierStatut;
        static readonly long DebutSession = DateTimeOffset.UtcNow.ToUnixTimeSeconds();

        public static bool StatutDiscordActif()
        {
            var p = Parametres();
            return p == null || !p.Has("statut_discord") || p.B("statut_discord");
        }

        static string IdApplicationDiscord()
        {
            string id = Config?.S("discord_client_id") ?? "";
            if (Regex.IsMatch(id, @"^\d{15,22}$")) return id;
            id = Parametres()?.S("discord_client_id") ?? "";
            if (Regex.IsMatch(id, @"^\d{15,22}$")) return id;
            if (Config == null || Config.S("serveur") == "") return null;
            try
            {
                var req = (HttpWebRequest)WebRequest.Create(UrlServeur("/connexion?port=65000&etat=statutdiscord"));
                req.AllowAutoRedirect = false;
                req.UserAgent = "7734-PacksGFX";
                req.Timeout = 6000;
                using (var rep = (HttpWebResponse)req.GetResponse())
                {
                    var m = Regex.Match(rep.Headers["Location"] ?? "", @"[?&]client_id=(\d{15,22})");
                    if (m.Success) { SetParametre("discord_client_id", m.Groups[1].Value); return m.Groups[1].Value; }
                }
            }
            catch { }
            return null;
        }

        static void EcrireTrame(Stream s, int opcode, string json)
        {
            byte[] corps = Encoding.UTF8.GetBytes(json);
            var t = new byte[8 + corps.Length];
            BitConverter.GetBytes(opcode).CopyTo(t, 0);
            BitConverter.GetBytes(corps.Length).CopyTo(t, 4);
            corps.CopyTo(t, 8);
            s.Write(t, 0, t.Length); s.Flush();
        }

        // Lecture avec délai : si Discord ne répond pas, on abandonne au lieu de rester bloqué (le verrou serait gardé)
        static int LireAvecDelai(Stream s, byte[] b, int pos, int n)
        {
            var t = s.ReadAsync(b, pos, n);
            if (!t.Wait(3000)) { s.Dispose(); throw new IOException("Discord ne répond pas"); }
            return t.Result;
        }

        static string LireTrame(Stream s)
        {
            var entete = new byte[8];
            int lu = 0;
            while (lu < 8) { int n = LireAvecDelai(s, entete, lu, 8 - lu); if (n <= 0) throw new IOException("Discord fermé"); lu += n; }
            int longueur = BitConverter.ToInt32(entete, 4);
            if (longueur < 0 || longueur > 1 << 20) throw new IOException("Trame Discord invalide");
            var corps = new byte[longueur]; lu = 0;
            while (lu < longueur) { int n = LireAvecDelai(s, corps, lu, longueur - lu); if (n <= 0) throw new IOException("Discord fermé"); lu += n; }
            return Encoding.UTF8.GetString(corps);
        }

        static NamedPipeClientStream OuvrirTubeDiscord(string idApp)
        {
            for (int i = 0; i < 10; i++)
            {
                var t = new NamedPipeClientStream(".", "discord-ipc-" + i, PipeDirection.InOut, PipeOptions.Asynchronous);
                try
                {
                    t.Connect(300);
                    EcrireTrame(t, 0, Json.Ecrire(new JObj { ["v"] = 1, ["client_id"] = idApp }, false));
                    LireTrame(t);   // READY
                    return t;
                }
                catch { t.Dispose(); }
            }
            return null;
        }

        // Met le statut à jour en arrière-plan (sans jamais bloquer l'interface). details = null : statut effacé.
        public static void DefinirStatutDiscord(string details, string etat)
        {
            if (!StatutDiscordActif()) details = null;
            string cle = details + "|" + etat;
            Task.Run(() =>
            {
                lock (verrouStatut)
                {
                    if (cle == dernierStatut && tubeDiscord != null) return;
                    try
                    {
                        if (tubeDiscord == null || !tubeDiscord.IsConnected)
                        {
                            tubeDiscord?.Dispose(); tubeDiscord = null;
                            if (details == null) { dernierStatut = cle; return; }
                            string idApp = IdApplicationDiscord();
                            if (idApp == null) return;
                            tubeDiscord = OuvrirTubeDiscord(idApp);
                            if (tubeDiscord == null) return;
                        }
                        object activite = null;
                        if (details != null)
                        {
                            var a = new JObj { ["details"] = details };
                            if (!string.IsNullOrEmpty(etat)) a["state"] = etat;
                            a["timestamps"] = new JObj { ["start"] = DebutSession };
                            a["assets"] = new JObj { ["large_image"] = "logo", ["large_text"] = "7734 Packs" };
                            activite = a;
                        }
                        var cmd = new JObj
                        {
                            ["cmd"] = "SET_ACTIVITY",
                            ["args"] = new JObj { ["pid"] = Process.GetCurrentProcess().Id, ["activity"] = activite },
                            ["nonce"] = Guid.NewGuid().ToString()
                        };
                        EcrireTrame(tubeDiscord, 1, Json.Ecrire(cmd, false));
                        LireTrame(tubeDiscord);
                        dernierStatut = cle;
                    }
                    catch { try { tubeDiscord?.Dispose(); } catch { } tubeDiscord = null; }
                }
            });
        }

        public static void FermerStatutDiscord()
        {
            // Appelé en quittant : jamais plus d'une seconde d'attente. Fermer le tube suffit, Discord efface alors le statut.
            if (!Monitor.TryEnter(verrouStatut, 1000)) return;
            try { try { tubeDiscord?.Dispose(); } catch { } tubeDiscord = null; }
            finally { Monitor.Exit(verrouStatut); }
        }
    }
}
