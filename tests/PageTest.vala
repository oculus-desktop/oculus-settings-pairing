/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// The real page and dialogs: first against a backend in the test, then the D-Bus backend against stand-ins for
// oculus-pairingd and the session service (both on a GTestDBus bus of the test's own, which stands in for the
// system bus too), with a fake xfreerdp on the PATH.

[CCode (cname = "g_assert_cmpint", cheader_filename = "glib.h")]
extern void assert_cmpint64 (int64 n1, CompareOperator cmp, int64 n2);

class FakeBackend : Object, Pairing.Backend {
    public Pairing.State state = new Pairing.State ();
    public Gee.ArrayList<Pairing.Candidate> candidates = new Gee.ArrayList<Pairing.Candidate> ();
    public Gee.ArrayList<Pairing.AppInfo> apps = new Gee.ArrayList<Pairing.AppInfo> ();
    public Pairing.Progress progress = new Pairing.Progress ();
    public string sudo = "password";
    public string desktop_answer = "";
    public string? failure = null;
    // What the page asked for, in order
    public GenericArray<string> calls = new GenericArray<string> ();

    private void fail_if_asked () throws GLib.Error {
        if (failure != null) {
            throw new IOError.FAILED ("%s", failure);
        }
    }

    public async Pairing.State get_state () throws GLib.Error {
        fail_if_asked ();
        return state;
    }

    public async Gee.ArrayList<Pairing.Candidate> get_candidates () throws GLib.Error {
        return candidates;
    }

    public async Pairing.Progress pair (string peer_id) throws GLib.Error {
        calls.add ("pair " + peer_id);
        fail_if_asked ();
        return new Pairing.Progress () { link = "link-1", number = "482913" };
    }

    public async Pairing.Progress get_pairing (string link) throws GLib.Error {
        return progress;
    }

    public async void cancel_pairing (string link) throws GLib.Error {
        calls.add ("cancel " + link);
    }

    public async void accept (string link, string number) throws GLib.Error {
        calls.add ("accept %s %s".printf (link, number));
        fail_if_asked ();
    }

    public async void decline (string link) throws GLib.Error {
        calls.add ("decline " + link);
    }

    public async void unpair (string id) throws GLib.Error {
        calls.add ("unpair " + id);
    }

    public async string get_peer_sudo (string id) throws GLib.Error {
        return sudo;
    }

    public async string open_desktop (string id) throws GLib.Error {
        calls.add ("open " + id);
        fail_if_asked ();
        return desktop_answer;
    }

    public async void set_allow_desktop (string id, bool allow) throws GLib.Error {
        calls.add ("allow-desktop %s %s".printf (id, allow.to_string ()));
    }

    public async Gee.ArrayList<Pairing.AppInfo> get_apps (string id) throws GLib.Error {
        return apps;
    }

    public async void set_app (string id, string app, bool allowed) throws GLib.Error {
        calls.add ("app %s %s %s".printf (id, app, allowed.to_string ()));
    }
}

delegate bool Condition ();

void wait_until (Condition condition) {
    var timer = new Timer ();
    while (!condition ()) {
        assert_cmpfloat (timer.elapsed (), CompareOperator.LT, 15);
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (2000);
        }
    }
}

void collect (Gtk.Widget root, Type type, GenericArray<Gtk.Widget> into) {
    if (root.get_type ().is_a (type)) {
        into.add (root);
    }
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        collect (child, type, into);
    }
}

GenericArray<Gtk.Widget> all (Gtk.Widget root, Type type) {
    var found = new GenericArray<Gtk.Widget> ();
    collect (root, type, found);
    return found;
}

// The label whose text holds these words and that nothing hides
Gtk.Label? label (Gtk.Widget root, string part) {
    var labels = all (root, typeof (Gtk.Label));
    foreach (unowned var widget in labels.data) {
        var found = (Gtk.Label) widget;
        if (part in found.label) {
            bool shown = true;
            for (Gtk.Widget? w = found; w != null && w != root; w = w.get_parent ()) {
                shown = shown && w.visible;
            }
            if (shown) {
                return found;
            }
        }
    }
    return null;
}

Gtk.Button button (Gtk.Widget root, string text) {
    var buttons = all (root, typeof (Gtk.Button));
    foreach (unowned var widget in buttons.data) {
        if (((Gtk.Button) widget).label == text) {
            return (Gtk.Button) widget;
        }
    }
    error ("no button “%s”", text);
}

T? toplevel<T> () {
    var toplevels = Gtk.Window.get_toplevels ();
    for (uint i = 0; i < toplevels.get_n_items (); i++) {
        var window = (Gtk.Window) toplevels.get_item (i);
        if (window.get_type ().is_a (typeof (T)) && window.visible) {
            return (T) window;
        }
    }
    return null;
}

Gtk.Window present (Gtk.Widget child) {
    var window = new Gtk.Window () {
        child = child,
        default_width = 700,
        default_height = 700
    };
    window.present ();
    return window;
}

Pairing.PairInfo pair_info (string id, string name, bool online) {
    return new Pairing.PairInfo () {
        id = id, peer_name = name, peer_account = "alex", alias = name.down (), online = online
    };
}

// Each page case has a backend of its own, and whatever windows it opened are gone after it
FakeBackend backend;

void page_up (void* fixture) {
    backend = new FakeBackend ();
}

void page_down (void* fixture) {
    // GLib also calls this for a case that a filtered run leaves out, which was never set up
    if (backend == null) {
        return;
    }
    var toplevels = Gtk.Window.get_toplevels ();
    Gtk.Window[] open = {};
    for (uint i = 0; i < toplevels.get_n_items (); i++) {
        open += (Gtk.Window) toplevels.get_item (i);
    }
    foreach (unowned var window in open) {
        window.destroy ();
    }
    backend = null;
}

void test_parsing () {
    try {
        var state = Pairing.State.parse ("""{"tailscale": true, "account": "alex", "eligible": "",
            "pairs": [{"id": "1", "peer-name": "Den", "peer-account": "sam", "alias": "den", "online": true,
                       "created": 1700000000, "allow-desktop": false}, {"id": "2"}],
            "waiting": [{"name": "Old"}],
            "requests": [{"link": "l", "peer-name": "Deck", "peer-account": "alex"}]}""");
        assert_true (state.tailscale);
        assert_cmpstr (state.account, CompareOperator.EQ, "alex");
        assert_cmpint (state.pairs.size, CompareOperator.EQ, 2);
        var den = state.pairs[0];
        assert_cmpstr (den.peer_name, CompareOperator.EQ, "Den");
        assert_cmpstr (den.peer_account, CompareOperator.EQ, "sam");
        assert_cmpstr (den.alias, CompareOperator.EQ, "den");
        assert_true (den.online);
        assert_false (den.allow_desktop);
        assert_cmpint64 (den.created, CompareOperator.EQ, 1700000000);
        // What an older service leaves out: off, and Open Desktop allowed
        assert_false (state.pairs[1].online);
        assert_true (state.pairs[1].allow_desktop);
        assert_cmpstr (state.waiting[0], CompareOperator.EQ, "Old");
        assert_cmpstr (state.requests[0].link, CompareOperator.EQ, "l");
        assert_cmpstr (state.requests[0].peer_name, CompareOperator.EQ, "Deck");

        var candidates = Pairing.State.parse_candidates ("""[{"id": "a", "name": "PC", "os": "linux"}]""");
        assert_cmpint (candidates.size, CompareOperator.EQ, 1);
        assert_cmpstr (candidates[0].id, CompareOperator.EQ, "a");
        assert_cmpstr (candidates[0].os, CompareOperator.EQ, "linux");

        var progress = Pairing.Progress.parse ("""{"state": "failed", "reason": "They declined"}""");
        assert_cmpstr (progress.state, CompareOperator.EQ, "failed");
        assert_cmpstr (progress.reason, CompareOperator.EQ, "They declined");
        // An answer with no state is not taken for success
        assert_cmpstr (Pairing.Progress.parse ("{}").state, CompareOperator.EQ, "failed");
    } catch (GLib.Error e) {
        error ("%s", e.message);
    }

    bool refused = false;
    try {
        Pairing.State.parse ("not json");
    } catch (GLib.Error e) {
        refused = true;
    }
    assert_true (refused);
}

void test_page_list () {
    backend.failure = "no service";
    var page = new Pairing.Page (backend);
    present (page);
    wait_until (() => label (page, "Pairing isn't available: no service") != null);

    backend.failure = null;
    backend.changed ();
    wait_until (() => label (page, "Tailscale isn't connected") != null);
    assert_false (button (page, "Pair a Computer…").sensitive);

    backend.state.tailscale = true;
    backend.state.eligible = "A child account cannot pair";
    backend.changed ();
    wait_until (() => label (page, "A child account cannot pair") != null);
    assert_false (button (page, "Pair a Computer…").sensitive);

    backend.state.eligible = "";
    backend.state.pairs.add (pair_info ("1", "Workshop", true));
    backend.state.pairs.add (pair_info ("2", "Den", false));
    backend.state.waiting.add ("Old");
    backend.state.waiting.add ("Older");
    backend.state.requests.add (new Pairing.RequestInfo () { link = "r", peer_name = "Deck", peer_account = "alex" });
    backend.changed ();
    wait_until (() => label (page, "Workshop") != null);
    assert_true (button (page, "Pair a Computer…").sensitive);
    assert_null (label (page, "A child account cannot pair"));
    assert_nonnull (label (page, "Account alex · On"));
    assert_nonnull (label (page, "Account alex · Not on right now"));
    assert_nonnull (label (page, "Waiting for Old, Older"));
    assert_nonnull (label (page, "Deck wants to pair with your account"));

    button (page, "Review…").clicked ();
    var request = toplevel<Pairing.RequestDialog> ();
    assert_nonnull (request);
    assert_cmpstr (request.request.link, CompareOperator.EQ, "r");
    request.destroy ();

    button (page, "Pair a Computer…").clicked ();
    var dialog = toplevel<Pairing.PairDialog> ();
    assert_nonnull (dialog);
    dialog.destroy ();

    // A row opens that computer; the back button returns
    var lists = all (page, typeof (Gtk.ListBox));
    var list = (Gtk.ListBox) lists[0];
    list.row_activated (list.get_row_at_index (1));
    var details = all (page, typeof (Pairing.DetailView));
    assert_cmpint (details.length, CompareOperator.EQ, 1);
    assert_cmpstr (((Pairing.DetailView) details[0]).pair.id, CompareOperator.EQ, "2");
    var back = button (page, "Paired Computers");
    assert_true (back.visible);
    back.clicked ();
    assert_false (back.visible);

    // What is gone from the service goes from the page
    backend.state = new Pairing.State () { tailscale = true };
    backend.changed ();
    wait_until (() => label (page, "Workshop") == null);
    assert_nonnull (label (page, "No Paired Computers"));
    assert_null (label (page, "Waiting for"));
    assert_null (label (page, "wants to pair"));
}

void test_detail () {
    backend.sudo = "passwordless";
    backend.apps.add (new Pairing.AppInfo () { app = "org.example.Notes", allowed = false });
    var view = new Pairing.DetailView (backend, pair_info ("1", "Den", true));
    var window = present (view);
    wait_until (() => label (view, "Works without a password") != null);
    assert_nonnull (label (view, "ssh den"));
    wait_until (() => label (view, "Apps that may use Den") != null);

    var switches = all (view, typeof (Gtk.Switch));
    assert_cmpint (switches.length, CompareOperator.EQ, 2);
    ((Gtk.Switch) switches[0]).active = false;
    ((Gtk.Switch) switches[1]).active = true;
    wait_until (() => backend.calls.length == 2);
    assert_cmpstr (backend.calls[0], CompareOperator.EQ, "allow-desktop 1 false");
    assert_cmpstr (backend.calls[1], CompareOperator.EQ, "app 1 org.example.Notes true");

    // Unpair asks first
    button (view, "Unpair…").clicked ();
    var confirm = toplevel<Granite.MessageDialog> ();
    assert_nonnull (confirm);
    assert_true ("Unpair from Den?" in confirm.primary_text);
    confirm.response (Gtk.ResponseType.CANCEL);
    assert_cmpint (backend.calls.length, CompareOperator.EQ, 2);
    bool unpaired = false;
    view.unpaired.connect (() => unpaired = true);
    button (view, "Unpair…").clicked ();
    toplevel<Granite.MessageDialog> ().response (Gtk.ResponseType.ACCEPT);
    wait_until (() => unpaired);
    assert_cmpstr (backend.calls[2], CompareOperator.EQ, "unpair 1");
    window.destroy ();

    backend.sudo = "password";
    var asking = new Pairing.DetailView (backend, pair_info ("1", "Den", true));
    wait_until (() => label (asking, "Asks for alex's password there") != null);
    backend.sudo = "none";
    var refused = new Pairing.DetailView (backend, pair_info ("1", "Den", true));
    wait_until (() => label (refused, "alex can't use sudo on Den") != null);
    var off = new Pairing.DetailView (backend, pair_info ("1", "Den", false));
    wait_until (() => label (off, "Not known while Den is off") != null);
    assert_false (button (off, "Open Desktop").sensitive);
}

// A fake xfreerdp, first on the PATH, that writes down what it was given
string viewer_dir;
string viewer_log;
string path_before;

void viewer_up (void* fixture) {
    page_up (fixture);
    try {
        viewer_dir = DirUtils.make_tmp ("pairing-test-XXXXXX");
        viewer_log = Path.build_filename (viewer_dir, "viewer.log");
        var viewer = Path.build_filename (viewer_dir, "xfreerdp");
        FileUtils.set_contents (viewer,
            "#!/bin/sh\n{ echo \"arguments: $*\"; cat; } > '%s'\nexit ${FAKE_VIEWER_STATUS:-0}\n".printf (viewer_log));
        FileUtils.chmod (viewer, 0755);
    } catch (GLib.Error e) {
        error ("%s", e.message);
    }
    path_before = Environment.get_variable ("PATH");
    Environment.set_variable ("PATH", viewer_dir + ":" + path_before, true);
}

void viewer_down (void* fixture) {
    if (viewer_dir == null) {
        return;
    }
    Environment.set_variable ("PATH", path_before, true);
    Environment.unset_variable ("FAKE_VIEWER_STATUS");
    FileUtils.remove (viewer_log);
    FileUtils.remove (Path.build_filename (viewer_dir, "xfreerdp"));
    DirUtils.remove (viewer_dir);
    viewer_dir = null;
    page_down (fixture);
}

string viewer_got () {
    try {
        string text;
        FileUtils.get_contents (viewer_log, out text);
        return text;
    } catch (FileError e) {
        return "";
    }
}

void test_open_desktop () {
    backend.failure = "Den said no";
    var view = new Pairing.DetailView (backend, pair_info ("1", "Den", true));
    present (view);
    var open = button (view, "Open Desktop");
    open.clicked ();
    wait_until (() => label (view, "Den said no") != null);
    assert_true (open.sensitive);

    backend.failure = null;
    backend.desktop_answer = """{"address": "fd7a::1", "port": 3390, "username": "u", "password": "s3cret",
                                "fingerprint": "ab:cd"}""";
    FileUtils.remove (viewer_log);
    open.clicked ();
    wait_until (() => "/log-level:ERROR" in viewer_got ());
    var got = viewer_got ();
    // The password goes on standard input, never on the command line
    assert_true (got.has_prefix ("arguments: /args-from:stdin\n"));
    assert_true ("/v:[fd7a::1]:3390\n" in got);
    assert_true ("/u:u\n" in got);
    assert_true ("/p:s3cret\n" in got);
    assert_true ("/cert:fingerprint:sha256:ab:cd\n" in got);
    assert_true ("/t:Den\n" in got);
    assert_null (label (view, "could not be opened"));

    // A viewer that fails straight away is reported
    Environment.set_variable ("FAKE_VIEWER_STATUS", "1", true);
    open.clicked ();
    wait_until (() => label (view, "The desktop could not be opened.") != null);
}

Pairing.PairDialog pair_dialog () {
    var dialog = new Pairing.PairDialog (null, backend);
    dialog.present ();
    return dialog;
}

void test_pair_dialog () {
    var none = pair_dialog ();
    wait_until (() => label (none, "No other computer of yours") != null);
    assert_false (none.get_widget_for_response (Gtk.ResponseType.APPLY).sensitive);
    none.response (Gtk.ResponseType.CANCEL);

    backend.candidates.add (new Pairing.Candidate () { id = "a", name = "PC", os = "windows" });
    backend.candidates.add (new Pairing.Candidate () { id = "b", name = "Book", os = "macOS" });
    var dialog = pair_dialog ();
    wait_until (() => label (dialog, "Book") != null);
    assert_nonnull (label (dialog, "Windows computer"));
    assert_nonnull (label (dialog, "Mac"));
    var pair = dialog.get_widget_for_response (Gtk.ResponseType.APPLY);
    assert_false (pair.sensitive);
    var lists = all (dialog, typeof (Gtk.ListBox));
    var list = (Gtk.ListBox) lists[0];
    list.select_row (list.get_row_at_index (1));
    assert_true (pair.sensitive);
    dialog.response (Gtk.ResponseType.APPLY);
    wait_until (() => label (dialog, "482 913") != null);
    assert_nonnull (label (dialog, "Open Settings on Book"));
    // Closing it while it waits calls the pairing off
    dialog.response (Gtk.ResponseType.CANCEL);
    wait_until (() => backend.calls.length == 2);
    assert_cmpstr (backend.calls[0], CompareOperator.EQ, "pair b");
    assert_cmpstr (backend.calls[1], CompareOperator.EQ, "cancel link-1");

    // The other computer says no
    backend.candidates.remove_at (1);
    backend.progress = new Pairing.Progress () { state = "failed", reason = "They declined" };
    var declined = pair_dialog ();
    var accept = declined.get_widget_for_response (Gtk.ResponseType.APPLY);
    // The only candidate is chosen already
    wait_until (() => accept.sensitive);
    declined.response (Gtk.ResponseType.APPLY);
    wait_until (() => label (declined, "They declined") != null);
    assert_cmpstr (((Gtk.Button) declined.get_widget_for_response (Gtk.ResponseType.CANCEL)).label, CompareOperator.EQ, "Close");
    declined.destroy ();

    // Done: the dialog goes by itself, and nothing is called off
    backend.progress = new Pairing.Progress () { state = "done" };
    backend.calls.remove_range (0, backend.calls.length);
    var done = pair_dialog ();
    wait_until (() => done.get_widget_for_response (Gtk.ResponseType.APPLY).sensitive);
    done.response (Gtk.ResponseType.APPLY);
    wait_until (() => !done.visible);
    assert_cmpint (backend.calls.length, CompareOperator.EQ, 1);

    backend.failure = "Not allowed";
    var failed = pair_dialog ();
    wait_until (() => failed.get_widget_for_response (Gtk.ResponseType.APPLY).sensitive);
    failed.response (Gtk.ResponseType.APPLY);
    wait_until (() => label (failed, "Not allowed") != null);
}

void test_request_dialog () {
    var request = new Pairing.RequestInfo () { link = "r", peer_name = "Deck", peer_account = "alex" };
    var dialog = new Pairing.RequestDialog (null, backend, request);
    dialog.present ();
    var accept = dialog.get_widget_for_response (Gtk.ResponseType.ACCEPT);
    var entries = all (dialog, typeof (Gtk.Entry));
    var entry = (Gtk.Entry) entries[0];
    entry.text = "482 91";
    assert_false (accept.sensitive);
    entry.text = "482 913";
    assert_true (accept.sensitive);

    backend.failure = "Wrong number";
    dialog.response (Gtk.ResponseType.ACCEPT);
    wait_until (() => label (dialog, "Wrong number") != null);
    assert_true (accept.sensitive);
    assert_cmpstr (backend.calls[0], CompareOperator.EQ, "accept r 482913");

    backend.failure = null;
    dialog.response (Gtk.ResponseType.ACCEPT);
    wait_until (() => !dialog.visible);

    var other = new Pairing.RequestDialog (null, backend, request);
    other.response (Gtk.ResponseType.CANCEL);
    wait_until (() => backend.calls.length == 3);
    assert_cmpstr (backend.calls[2], CompareOperator.EQ, "decline r");
}

// Stand-ins for the two services, on a thread of their own
[DBus (name = "com.oculusdesktop.PairingD1")]
public class FakeDaemon : Object {
    public signal void changed ();
    internal GenericArray<string> calls = new GenericArray<string> ();

    public string get_state () throws GLib.Error {
        return """{"tailscale": true, "account": "alex", "pairs": [{"id": "9", "peer-name": "Loft"}],
                   "waiting": [], "requests": []}""";
    }
    public string get_candidates () throws GLib.Error {
        return """[{"id": "c1", "name": "Loft"}]""";
    }
    public string pair (string peer_id) throws GLib.Error {
        calls.add ("pair " + peer_id);
        return """{"link": "L1", "number": "123456"}""";
    }
    public string get_pairing (string link) throws GLib.Error {
        return """{"state": "waiting", "number": "123456"}""";
    }
    public void cancel_pairing (string link) throws GLib.Error {
        calls.add ("cancel " + link);
    }
    public void accept (string link, string number) throws GLib.Error {
        calls.add ("accept %s %s".printf (link, number));
    }
    public void decline (string link) throws GLib.Error {
        calls.add ("decline " + link);
    }
    public void unpair (string pair_id) throws GLib.Error {
        calls.add ("unpair " + pair_id);
    }
    public string get_peer_sudo (string pair_id) throws GLib.Error {
        return "none";
    }
    public string open_desktop (string pair_id) throws GLib.Error {
        return "answer for " + pair_id;
    }
    public void set_allow_desktop (string pair_id, bool allow) throws GLib.Error {
        calls.add ("allow %s %s".printf (pair_id, allow.to_string ()));
    }
}

[DBus (name = "com.oculusdesktop.Pairing1")]
public class FakeSession : Object {
    internal GenericArray<string> calls = new GenericArray<string> ();

    public string apps (string peer) throws GLib.Error {
        return """[{"app": "org.example.Notes", "allowed": true}]""";
    }
    public void set_app (string peer, string app, bool allowed) throws GLib.Error {
        calls.add ("set %s %s %s".printf (peer, app, allowed.to_string ()));
    }
}

FakeDaemon daemon_service;
FakeSession session_service;
int services_ready = 0;

void* serve () {
    var context = new MainContext ();
    context.push_thread_default ();
    try {
        var connection = new DBusConnection.for_address_sync (
            Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS"),
            DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
        connection.register_object ("/com/oculusdesktop/PairingD1", daemon_service);
        connection.register_object ("/com/oculusdesktop/Pairing1", session_service);
        foreach (var name in new string[] { "com.oculusdesktop.PairingD1", "com.oculusdesktop.Pairing1" }) {
            connection.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                "RequestName", new Variant ("(su)", name, 0), null, DBusCallFlags.NONE, -1);
        }
        AtomicInt.set (ref services_ready, 1);
        new MainLoop (context).run ();
    } catch (GLib.Error e) {
        error ("%s", e.message);
    }
    return null;
}

async void use_dbus_backend () {
    var backend = new Pairing.DBusBackend ();
    try {
        var state = yield backend.get_state ();
        assert_cmpint (state.pairs.size, CompareOperator.EQ, 1);
        assert_cmpstr (state.pairs[0].peer_name, CompareOperator.EQ, "Loft");
        assert_cmpstr ((yield backend.get_candidates ())[0].id, CompareOperator.EQ, "c1");
        var started = yield backend.pair ("c1");
        assert_cmpstr (started.link, CompareOperator.EQ, "L1");
        assert_cmpstr (started.number, CompareOperator.EQ, "123456");
        assert_cmpstr (started.state, CompareOperator.EQ, "waiting");
        assert_cmpstr ((yield backend.get_pairing ("L1")).state, CompareOperator.EQ, "waiting");
        yield backend.cancel_pairing ("L1");
        yield backend.accept ("L2", "654321");
        yield backend.decline ("L3");
        yield backend.unpair ("9");
        assert_cmpstr ((yield backend.get_peer_sudo ("9")), CompareOperator.EQ, "none");
        assert_cmpstr ((yield backend.open_desktop ("9")), CompareOperator.EQ, "answer for 9");
        yield backend.set_allow_desktop ("9", false);
        var apps = yield backend.get_apps ("9");
        assert_cmpint (apps.size, CompareOperator.EQ, 1);
        assert_cmpstr (apps[0].app, CompareOperator.EQ, "org.example.Notes");
        assert_true (apps[0].allowed);
        yield backend.set_app ("9", "org.example.Notes", false);

        // The daemon's signal reaches the page
        var heard = false;
        backend.changed.connect (() => heard = true);
        daemon_service.changed ();
        Timeout.add (500, use_dbus_backend.callback);
        yield;
        assert_true (heard);
    } catch (GLib.Error e) {
        error ("%s", e.message);
    }
}

void test_dbus_backend () {
    var done = false;
    use_dbus_backend.begin ((obj, res) => {
        use_dbus_backend.end (res);
        done = true;
    });
    wait_until (() => done);
    var expected = "pair c1,cancel L1,accept L2 654321,decline L3,unpair 9,allow 9 false";
    assert_cmpstr (string.joinv (",", daemon_service.calls.data), CompareOperator.EQ, expected);
    assert_cmpstr (session_service.calls[0], CompareOperator.EQ, "set 9 org.example.Notes false");
}

void test_plug () {
    var plug = new Pairing.Plug ();
    var page = plug.get_widget ();
    assert_true (plug.get_widget () == page);
    var window = present (page);
    // The plug's page talks to the daemon (here the stand-in)
    wait_until (() => label (page, "Loft") != null);
    window.destroy ();

    var done = false;
    plug.search.begin ("pair", (obj, res) => {
        var results = plug.search.end (res);
        assert_true (results.has_key ("Paired Computers → Pair a Computer"));
        done = true;
    });
    wait_until (() => done);
}

int main (string[] args) {
    Test.init (ref args);
    // Before GTK: its warnings at start are not failures
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    // A session bus of the test's own, up before GTK: starting it forks, and it hides the display
    var display = Environment.get_variable ("DISPLAY");
    var wayland = Environment.get_variable ("WAYLAND_DISPLAY");
    var runtime_dir = Environment.get_variable ("XDG_RUNTIME_DIR");
    var bus = new TestDBus (TestDBusFlags.NONE);
    bus.add_service_dir ("/usr/share/dbus-1/services"); // as any session bus has, for the portal Granite asks
    bus.up ();
    if (display != null) {
        Environment.set_variable ("DISPLAY", display, true);
    }
    if (wayland != null) {
        Environment.set_variable ("WAYLAND_DISPLAY", wayland, true);
    }
    if (runtime_dir != null) {
        Environment.set_variable ("XDG_RUNTIME_DIR", runtime_dir, true);
    }
    // The "system bus" is the same private one: the real one is never touched
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", bus.get_bus_address (), true);
    // Stopping the bus at the end closes GLib's shared connections to it, which must not end the program. Held, as a
    // connection made anew would be willing to again
    DBusConnection shared_session;
    DBusConnection shared_system;
    try {
        shared_session = Bus.get_sync (BusType.SESSION);
        shared_session.exit_on_close = false;
        shared_system = Bus.get_sync (BusType.SYSTEM);
        shared_system.exit_on_close = false;
    } catch (IOError e) {
        error ("%s", e.message);
    }

    if (!Gtk.init_check ()) {
        bus.stop ();
        return 77;
    }
    Adw.init ();
    Granite.init ();

    daemon_service = new FakeDaemon ();
    session_service = new FakeSession ();
    new Thread<void*> ("services", serve);
    while (AtomicInt.get (ref services_ready) == 0) {
        Thread.usleep (1000);
    }

    Test.add_func ("/pairing/parsing", test_parsing);
    var pages = new TestSuite ("pages");
    pages.add (new TestCase ("page", page_up, (fixture) => test_page_list (), page_down));
    pages.add (new TestCase ("detail", page_up, (fixture) => test_detail (), page_down));
    pages.add (new TestCase ("open-desktop", viewer_up, (fixture) => test_open_desktop (), viewer_down));
    pages.add (new TestCase ("pair-dialog", page_up, (fixture) => test_pair_dialog (), page_down));
    pages.add (new TestCase ("request-dialog", page_up, (fixture) => test_request_dialog (), page_down));
    TestSuite.get_root ().add_suite ((owned) pages);
    Test.add_func ("/pairing/dbus-backend", test_dbus_backend);
    Test.add_func ("/pairing/plug", test_plug);
    var result = Test.run ();
    // Not down (): the connections GLib keeps to the two buses live as long as the program
    bus.stop ();
    return result;
}
