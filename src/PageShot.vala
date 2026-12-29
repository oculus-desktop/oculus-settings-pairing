// Shows the page, or one of its dialogs, with made-up data and saves a screenshot, for checking them off-screen.
// Not installed. Usage: page-shot MODE OUT.png, MODE one of list, empty, choose, number, request, detail, tailscale.
class DemoBackend : Object, Pairing.Backend {
    public bool empty = false;
    public bool tailscale = true;
    public bool requests = false;

    public async Pairing.State get_state () throws GLib.Error {
        var state = new Pairing.State () { tailscale = tailscale, account = "alex" };
        if (!empty) {
            state.pairs.add (new Pairing.PairInfo () {
                id = "0123456789abcdef", peer_name = "Workshop PC", peer_account = "alex", alias = "workshop-pc",
                online = true, created = 1700000000
            });
            state.pairs.add (new Pairing.PairInfo () {
                id = "fedcba9876543210", peer_name = "Den Laptop", peer_account = "alex", alias = "den-laptop",
                online = false, created = 1700000000
            });
            state.waiting.add ("Old Desktop");
        }
        if (requests) {
            state.requests.add (new Pairing.RequestInfo () { link = "aa", peer_name = "Deck Laptop", peer_account = "alex" });
        }
        return state;
    }

    public async Gee.ArrayList<Pairing.Candidate> get_candidates () throws GLib.Error {
        var list = new Gee.ArrayList<Pairing.Candidate> ();
        list.add (new Pairing.Candidate () { id = "1", name = "Workshop PC", os = "linux" });
        list.add (new Pairing.Candidate () { id = "2", name = "Den Laptop", os = "linux" });
        return list;
    }

    public async Pairing.Progress pair (string peer_id) throws GLib.Error {
        return new Pairing.Progress () { link = "aa", number = "482913" };
    }

    public async Pairing.Progress get_pairing (string link) throws GLib.Error {
        return new Pairing.Progress ();
    }

    public async void cancel_pairing (string link) throws GLib.Error {
    }

    public async void accept (string link, string number) throws GLib.Error {
    }

    public async void decline (string link) throws GLib.Error {
    }

    public async void unpair (string id) throws GLib.Error {
    }

    public async string get_peer_sudo (string id) throws GLib.Error {
        return "passwordless";
    }

    public async string open_desktop (string id) throws GLib.Error {
        throw new IOError.FAILED ("Demo");
    }

    public async void set_allow_desktop (string id, bool allow) throws GLib.Error {
    }

    public async Gee.ArrayList<Pairing.AppInfo> get_apps (string id) throws GLib.Error {
        var list = new Gee.ArrayList<Pairing.AppInfo> ();
        list.add (new Pairing.AppInfo () { app = "com.oculusdesktop.Marble", allowed = true });
        list.add (new Pairing.AppInfo () { app = "org.example.Notes", allowed = false });
        return list;
    }

    public async void set_app (string id, string app, bool allowed) throws GLib.Error {
    }
}

async void start_real_pairing (Pairing.Backend backend, Pairing.PairDialog dialog) {
    try {
        var candidates = yield backend.get_candidates ();
        var progress = yield backend.pair (candidates[0].id);
        dialog.show_number (candidates[0].name, progress.number);
    } catch (GLib.Error e) {
        warning ("%s", e.message);
    }
}

delegate void Shown (Gtk.Window window);

async void real_request (Gtk.Window host, Pairing.Backend backend, Shown shown) {
    try {
        var state = yield backend.get_state ();
        if (state.requests.size > 0) {
            var dialog = new Pairing.RequestDialog (host, backend, state.requests[0]);
            dialog.present ();
            shown (dialog);
        }
    } catch (GLib.Error e) {
        warning ("%s", e.message);
    }
}

async void real_detail (Pairing.Page page, Pairing.Backend backend) {
    try {
        var state = yield backend.get_state ();
        if (state.pairs.size > 0) {
            page.show_detail (state.pairs[0]);
        }
    } catch (GLib.Error e) {
        warning ("%s", e.message);
    }
}

int main (string[] args) {
    var mode = args.length > 1 ? args[1] : "list";
    var out_path = args.length > 2 ? args[2] : "page.png";
    Gtk.init ();
    Granite.init ();
    if ((Environment.get_variable ("GTK_THEME") ?? "").has_suffix (":dark")) {
        Gtk.Settings.get_default ().gtk_interface_color_scheme = Gtk.InterfaceColorScheme.DARK;
    }
    var loop = new MainLoop ();
    // real-*: the page and dialogs against the running oculus-pairingd, for the two-VM harness
    var real = mode.has_prefix ("real-");
    Pairing.Backend backend = real ? (Pairing.Backend) new Pairing.DBusBackend () : new DemoBackend () {
        empty = mode == "empty" || mode == "tailscale",
        tailscale = mode != "tailscale",
        requests = mode == "list"
    };
    // real-list, real-choose, real-number, real-request, real-detail
    if (real) {
        mode = mode.substring (5);
        if (mode == "request" || mode == "detail") {
            mode += "-real";
        }
    }

    var host = new Gtk.Window () {
        default_width = 760,
        default_height = 640
    };
    Gtk.Window shot = host;
    if (mode == "icon") {
        // How the plug's icon looks in the Settings grid, from the installed icon theme
        var grid = new Gtk.Box (HORIZONTAL, 24) { margin_top = 24, margin_bottom = 24, margin_start = 24, margin_end = 24 };
        foreach (var size in new int[] { 48, 32 }) {
            var cell = new Gtk.Box (VERTICAL, 6);
            cell.append (new Gtk.Image.from_icon_name ("com.oculusdesktop.settings.pairing") { pixel_size = size });
            cell.append (new Gtk.Label (_("Paired Computers")));
            grid.append (cell);
        }
        grid.add_css_class ("background");
        host.child = grid;
        host.present ();
        Timeout.add_seconds (2, () => {
            var paintable = new Gtk.WidgetPaintable (grid);
            var snapshot = new Gtk.Snapshot ();
            paintable.snapshot (snapshot, grid.get_width (), grid.get_height ());
            var texture = host.get_native ().get_renderer ().render_texture (snapshot.free_to_node (),
                Graphene.Rect ().init (0, 0, grid.get_width (), grid.get_height ()));
            texture.save_to_png (out_path);
            loop.quit ();
            return Source.REMOVE;
        });
        loop.run ();
        return 0;
    }
    var page = new Pairing.Page (backend);
    page.add_css_class ("background");
    host.child = page;
    host.present ();

    Timeout.add (700, () => {
        switch (mode) {
            case "choose":
                shot = new Pairing.PairDialog (host, backend);
                shot.present ();
                break;
            case "number":
                var dialog = new Pairing.PairDialog (host, backend);
                if (real) {
                    start_real_pairing.begin (backend, dialog);
                } else {
                    dialog.show_number ("Workshop PC", "482913");
                }
                shot = dialog;
                shot.present ();
                break;
            case "request-real":
                real_request.begin (host, backend, (dialog) => shot = dialog);
                break;
            case "detail-real":
                real_detail.begin (page, backend);
                break;
            case "request":
                shot = new Pairing.RequestDialog (host, backend,
                    new Pairing.RequestInfo () { link = "aa", peer_name = "Deck Laptop", peer_account = "alex" });
                shot.present ();
                break;
            case "detail":
                page.show_detail (new Pairing.PairInfo () {
                    id = "0123456789abcdef", peer_name = "Workshop PC", peer_account = "alex", alias = "workshop-pc",
                    online = true
                });
                break;
        }
        return Source.REMOVE;
    });
    Timeout.add_seconds (3, () => {
        var target = shot == host ? host.child : shot.child;
        var paintable = new Gtk.WidgetPaintable (target);
        var snapshot = new Gtk.Snapshot ();
        paintable.snapshot (snapshot, target.get_width (), target.get_height ());
        var node = snapshot.free_to_node ();
        var texture = shot.get_native ().get_renderer ().render_texture (node, Graphene.Rect ().init (0, 0, target.get_width (), target.get_height ()));
        texture.save_to_png (out_path);
        print ("saved %s\n", out_path);
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
    return 0;
}
