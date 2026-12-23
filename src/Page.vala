/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// The person's other computers, paired with this account. The service (oculus-pairingd) does everything.
public class Pairing.Page : Gtk.Box {
    public Backend backend { get; construct; }

    private Gtk.Stack stack;
    private Gtk.Box list_view;
    private Gtk.ListBox list;
    private Gtk.Box requests_box;
    private Gtk.Label message;
    private Gtk.Label waiting_label;
    private Gtk.Button pair_button;
    private Gtk.Box empty;
    private State? state = null;
    private uint refresh_timer = 0;
    private string shown_detail = "";

    public Page (Backend backend) {
        Object (backend: backend);
    }

    construct {
        orientation = VERTICAL;

        var intro = new Granite.HeaderLabel (_("Paired Computers")) {
            secondary_text = _("Your own computers on your Tailscale network, paired with this account. Paired computers can sign in to each other over SSH without a password, and apps can use them.")
        };

        message = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            visible = false
        };
        message.add_css_class (Granite.CssClass.DIM);

        requests_box = new Gtk.Box (VERTICAL, 6);

        list = new Gtk.ListBox () {
            selection_mode = NONE
        };
        list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        list.row_activated.connect ((row) => show_detail (state.pairs[row.get_index ()]));

        var none_title = new Gtk.Label (_("No Paired Computers")) {
            halign = CENTER
        };
        none_title.add_css_class (Granite.STYLE_CLASS_H2_LABEL);
        var none_text = new Gtk.Label (_("Pair another computer of yours to sign in to it without typing a password, and to let apps use its power.")) {
            wrap = true,
            justify = CENTER,
            max_width_chars = 44
        };
        none_text.add_css_class (Granite.CssClass.DIM);
        empty = new Gtk.Box (VERTICAL, 6) {
            margin_top = 48,
            margin_bottom = 24
        };
        empty.append (none_title);
        empty.append (none_text);

        waiting_label = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            visible = false
        };
        waiting_label.add_css_class (Granite.CssClass.DIM);

        pair_button = new Gtk.Button.with_label (_("Pair a Computer…")) {
            halign = START
        };
        pair_button.add_css_class (Granite.CssClass.SUGGESTED);
        pair_button.clicked.connect (() => new PairDialog ((Gtk.Window) get_root (), backend).present ());

        list_view = new Gtk.Box (VERTICAL, 12) {
            margin_top = 12,
            margin_bottom = 12,
            margin_start = 12,
            margin_end = 12
        };
        list_view.append (intro);
        list_view.append (message);
        list_view.append (requests_box);
        list_view.append (new Gtk.Frame (null) { child = list });
        list_view.append (empty);
        list_view.append (waiting_label);
        list_view.append (pair_button);

        stack = new Gtk.Stack () {
            transition_type = SLIDE_LEFT_RIGHT
        };
        stack.add_named (new Gtk.ScrolledWindow () {
            child = list_view,
            hscrollbar_policy = NEVER,
            vexpand = true
        }, "list");
        append (stack);

        backend.changed.connect (() => refresh.begin ());
        refresh_timer = Timeout.add_seconds (5, () => {
            refresh.begin ();
            return Source.CONTINUE;
        });
        destroy.connect (() => Source.remove (refresh_timer));
        refresh.begin ();
    }

    public async void refresh () {
        try {
            state = yield backend.get_state ();
        } catch (GLib.Error e) {
            state = null;
            message.label = _("Pairing isn't available: %s").printf (e.message);
            message.visible = true;
            return;
        }
        message.visible = false;
        if (!state.tailscale) {
            message.label = _("Tailscale isn't connected. Connect it in Network to pair computers.");
            message.visible = true;
        } else if (state.eligible != "") {
            message.label = state.eligible;
            message.visible = true;
        }
        pair_button.sensitive = state.tailscale && state.eligible == "";

        // Pairings
        Gtk.Widget? child;
        while ((child = list.get_first_child ()) != null) {
            list.remove (child);
        }
        foreach (var pair in state.pairs) {
            list.append (row_for (pair));
        }
        list.get_parent ().visible = state.pairs.size > 0;
        empty.visible = state.pairs.size == 0 && state.requests.size == 0;

        // Requests from other computers
        while ((child = requests_box.get_first_child ()) != null) {
            requests_box.remove (child);
        }
        foreach (var request in state.requests) {
            requests_box.append (request_banner (request));
        }

        // Unpairings the other computer has not heard about yet
        if (state.waiting.size > 0) {
            waiting_label.label = _("Waiting for %s: will finish when it is on").printf (string.joinv (", ", state.waiting.to_array ()));
            waiting_label.visible = true;
        } else {
            waiting_label.visible = false;
        }
    }

    private Gtk.Widget row_for (PairInfo pair) {
        var title = new Gtk.Label (pair.peer_name) {
            halign = START,
            xalign = 0
        };
        title.add_css_class (Granite.STYLE_CLASS_H4_LABEL);
        var detail = new Gtk.Label (_("Account %s · %s").printf (pair.peer_account, pair.online ? _("On") : _("Not on right now"))) {
            halign = START,
            xalign = 0
        };
        detail.add_css_class (Granite.CssClass.DIM);
        var text = new Gtk.Box (VERTICAL, 2) {
            hexpand = true,
            valign = CENTER
        };
        text.append (title);
        text.append (detail);
        var box = new Gtk.Box (HORIZONTAL, 12) {
            margin_top = 6,
            margin_bottom = 6,
            margin_start = 6,
            margin_end = 6
        };
        box.append (new Gtk.Image.from_icon_name ("com.oculusdesktop.settings.pairing.computer") { pixel_size = 32 });
        box.append (text);
        box.append (new Gtk.Image.from_icon_name ("go-next-symbolic"));
        return new Gtk.ListBoxRow () { child = box };
    }

    private Gtk.Widget request_banner (RequestInfo request) {
        var label = new Gtk.Label (_("%s wants to pair with your account").printf (request.peer_name)) {
            halign = START,
            xalign = 0,
            hexpand = true,
            wrap = true
        };
        var review = new Gtk.Button.with_label (_("Review…"));
        review.add_css_class (Granite.CssClass.SUGGESTED);
        review.clicked.connect (() => new RequestDialog ((Gtk.Window) get_root (), backend, request).present ());
        var box = new Gtk.Box (HORIZONTAL, 12) {
            margin_top = 6,
            margin_bottom = 6,
            margin_start = 12,
            margin_end = 12
        };
        box.append (label);
        box.append (review);
        var frame = new Gtk.Frame (null) { child = box };
        frame.add_css_class (Granite.STYLE_CLASS_CARD);
        return frame;
    }

    public void show_detail (PairInfo pair) {
        var existing = stack.get_child_by_name ("detail");
        if (existing != null) {
            stack.remove (existing);
        }
        var view = new DetailView (backend, pair);
        view.back.connect (show_list);
        view.unpaired.connect (() => {
            show_list ();
            refresh.begin ();
        });
        stack.add_named (view, "detail");
        shown_detail = pair.id;
        stack.visible_child_name = "detail";
    }

    public void show_list () {
        stack.visible_child_name = "list";
        shown_detail = "";
    }
}
