/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// What the page knows about the pairings of this account; read from oculus-pairingd's JSON.
public class Pairing.PairInfo : Object {
    public string id { get; set; default = ""; }
    public string peer_name { get; set; default = ""; }
    public string peer_account { get; set; default = ""; }
    public string alias { get; set; default = ""; }
    public bool online { get; set; default = false; }
    public int64 created { get; set; default = 0; }
    public bool allow_desktop { get; set; default = true; }
}

public class Pairing.RequestInfo : Object {
    public string link { get; set; default = ""; }
    public string peer_name { get; set; default = ""; }
    public string peer_account { get; set; default = ""; }
}

public class Pairing.Candidate : Object {
    public string id { get; set; default = ""; }
    public string name { get; set; default = ""; }
    public string os { get; set; default = ""; }
}

public class Pairing.State : Object {
    public bool tailscale { get; set; default = false; }
    public string account { get; set; default = ""; }
    public string eligible { get; set; default = ""; }
    public Gee.ArrayList<PairInfo> pairs = new Gee.ArrayList<PairInfo> ();
    public Gee.ArrayList<string> waiting = new Gee.ArrayList<string> ();
    public Gee.ArrayList<RequestInfo> requests = new Gee.ArrayList<RequestInfo> ();

    private static Json.Object object_of (string text) throws GLib.Error {
        var parser = new Json.Parser ();
        parser.load_from_data (text);
        return parser.get_root ().get_object ();
    }

    public static State parse (string text) throws GLib.Error {
        var root = object_of (text);
        var state = new State () {
            tailscale = root.get_boolean_member_with_default ("tailscale", false),
            account = root.get_string_member_with_default ("account", ""),
            eligible = root.get_string_member_with_default ("eligible", "")
        };
        foreach (var element in root.get_array_member ("pairs").get_elements ()) {
            var o = element.get_object ();
            state.pairs.add (new PairInfo () {
                id = o.get_string_member_with_default ("id", ""),
                peer_name = o.get_string_member_with_default ("peer-name", ""),
                peer_account = o.get_string_member_with_default ("peer-account", ""),
                alias = o.get_string_member_with_default ("alias", ""),
                online = o.get_boolean_member_with_default ("online", false),
                created = o.get_int_member_with_default ("created", 0),
                allow_desktop = o.get_boolean_member_with_default ("allow-desktop", true)
            });
        }
        foreach (var element in root.get_array_member ("waiting").get_elements ()) {
            state.waiting.add (element.get_object ().get_string_member_with_default ("name", ""));
        }
        foreach (var element in root.get_array_member ("requests").get_elements ()) {
            var o = element.get_object ();
            state.requests.add (new RequestInfo () {
                link = o.get_string_member_with_default ("link", ""),
                peer_name = o.get_string_member_with_default ("peer-name", ""),
                peer_account = o.get_string_member_with_default ("peer-account", "")
            });
        }
        return state;
    }

    public static Gee.ArrayList<Candidate> parse_candidates (string text) throws GLib.Error {
        var parser = new Json.Parser ();
        parser.load_from_data (text);
        var list = new Gee.ArrayList<Candidate> ();
        foreach (var element in parser.get_root ().get_array ().get_elements ()) {
            var o = element.get_object ();
            list.add (new Candidate () {
                id = o.get_string_member_with_default ("id", ""),
                name = o.get_string_member_with_default ("name", ""),
                os = o.get_string_member_with_default ("os", "")
            });
        }
        return list;
    }
}

public class Pairing.Progress : Object {
    /* "waiting", "done" or "failed" */
    public string state { get; set; default = "waiting"; }
    public string link { get; set; default = ""; }
    public string number { get; set; default = ""; }
    public string reason { get; set; default = ""; }

    public static Progress parse (string text) throws GLib.Error {
        var parser = new Json.Parser ();
        parser.load_from_data (text);
        var o = parser.get_root ().get_object ();
        return new Progress () {
            state = o.get_string_member_with_default ("state", "failed"),
            number = o.get_string_member_with_default ("number", ""),
            reason = o.get_string_member_with_default ("reason", "")
        };
    }
}

public interface Pairing.Backend : Object {
    public signal void changed ();
    public abstract async State get_state () throws GLib.Error;
    public abstract async Gee.ArrayList<Candidate> get_candidates () throws GLib.Error;
    /* Starts pairing; the person's password is asked on the way. Returns the link and its number. */
    public abstract async Progress pair (string peer_id) throws GLib.Error;
    public abstract async Progress get_pairing (string link) throws GLib.Error;
    public abstract async void cancel_pairing (string link) throws GLib.Error;
    public abstract async void accept (string link, string number) throws GLib.Error;
    public abstract async void decline (string link) throws GLib.Error;
    public abstract async void unpair (string id) throws GLib.Error;
    /* "none", "password" or "passwordless" */
    public abstract async string get_peer_sudo (string id) throws GLib.Error;
    /* What it takes to connect to the other computer's desktop: port, username, password, fingerprint, address */
    public abstract async string open_desktop (string id) throws GLib.Error;
    public abstract async void set_allow_desktop (string id, bool allow) throws GLib.Error;
    /* Apps that have asked to use the computer, and whether each may */
    public abstract async Gee.ArrayList<AppInfo> get_apps (string id) throws GLib.Error;
    public abstract async void set_app (string id, string app, bool allowed) throws GLib.Error;
}

public class Pairing.AppInfo : Object {
    public string app { get; set; default = ""; }
    public bool allowed { get; set; default = false; }
}

[DBus (name = "com.oculusdesktop.Pairing1")]
private interface Pairing.Session : Object {
    public abstract async string apps (string peer) throws GLib.Error;
    public abstract async void set_app (string peer, string app, bool allowed) throws GLib.Error;
}

[DBus (name = "com.oculusdesktop.PairingD1")]
private interface Pairing.Daemon : Object {
    public signal void changed ();
    public abstract async string get_state () throws GLib.Error;
    public abstract async string get_candidates () throws GLib.Error;
    public abstract async string pair (string peer_id) throws GLib.Error;
    public abstract async string get_pairing (string link) throws GLib.Error;
    public abstract async void cancel_pairing (string link) throws GLib.Error;
    public abstract async void accept (string link, string number) throws GLib.Error;
    public abstract async void decline (string link) throws GLib.Error;
    public abstract async void unpair (string pair_id) throws GLib.Error;
    public abstract async string get_peer_sudo (string pair_id) throws GLib.Error;
    public abstract async string open_desktop (string pair_id) throws GLib.Error;
    public abstract async void set_allow_desktop (string pair_id, bool allow) throws GLib.Error;
}

public class Pairing.DBusBackend : Object, Backend {
    private Daemon? daemon = null;

    private async Daemon connect () throws GLib.Error {
        if (daemon == null) {
            var proxy = yield Bus.get_proxy<Daemon> (BusType.SYSTEM, "com.oculusdesktop.PairingD1",
                                                     "/com/oculusdesktop/PairingD1");
            proxy.changed.connect (() => changed ());
            daemon = proxy;
        }
        return daemon;
    }

    public async State get_state () throws GLib.Error {
        return State.parse (yield (yield connect ()).get_state ());
    }

    public async Gee.ArrayList<Candidate> get_candidates () throws GLib.Error {
        return State.parse_candidates (yield (yield connect ()).get_candidates ());
    }

    public async Progress pair (string peer_id) throws GLib.Error {
        var parser = new Json.Parser ();
        parser.load_from_data (yield (yield connect ()).pair (peer_id));
        var o = parser.get_root ().get_object ();
        return new Progress () {
            state = "waiting", number = o.get_string_member_with_default ("number", ""),
            link = o.get_string_member_with_default ("link", "")
        };
    }

    public async Progress get_pairing (string link) throws GLib.Error {
        return Progress.parse (yield (yield connect ()).get_pairing (link));
    }

    public async void cancel_pairing (string link) throws GLib.Error {
        yield (yield connect ()).cancel_pairing (link);
    }

    public async void accept (string link, string number) throws GLib.Error {
        yield (yield connect ()).accept (link, number);
    }

    public async void decline (string link) throws GLib.Error {
        yield (yield connect ()).decline (link);
    }

    public async void unpair (string id) throws GLib.Error {
        yield (yield connect ()).unpair (id);
    }

    public async string get_peer_sudo (string id) throws GLib.Error {
        return yield (yield connect ()).get_peer_sudo (id);
    }

    public async string open_desktop (string id) throws GLib.Error {
        return yield (yield connect ()).open_desktop (id);
    }

    public async void set_allow_desktop (string id, bool allow) throws GLib.Error {
        yield (yield connect ()).set_allow_desktop (id, allow);
    }

    private Session? session = null;

    private async Session connect_session () throws GLib.Error {
        if (session == null) {
            session = yield Bus.get_proxy<Session> (BusType.SESSION, "com.oculusdesktop.Pairing1",
                                                    "/com/oculusdesktop/Pairing1");
        }
        return session;
    }

    public async Gee.ArrayList<AppInfo> get_apps (string id) throws GLib.Error {
        var parser = new Json.Parser ();
        parser.load_from_data (yield (yield connect_session ()).apps (id));
        var list = new Gee.ArrayList<AppInfo> ();
        foreach (var element in parser.get_root ().get_array ().get_elements ()) {
            var o = element.get_object ();
            list.add (new AppInfo () {
                app = o.get_string_member ("app"), allowed = o.get_boolean_member ("allowed")
            });
        }
        return list;
    }

    public async void set_app (string id, string app, bool allowed) throws GLib.Error {
        yield (yield connect_session ()).set_app (id, app, allowed);
    }
}
