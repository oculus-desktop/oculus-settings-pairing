/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// "Pair a Computer", on the computer that asks: pick one of your own computers, then read the number out on it.
public class Pairing.PairDialog : Granite.Dialog {
    public Backend backend { get; construct; }

    private Gtk.Stack stack;
    private Gtk.ListBox list;
    private Gtk.Label none_label;
    private Gtk.Spinner finding;
    private Gtk.Label number_label;
    private Gtk.Label waiting_label;
    private Gtk.Label failure_label;
    private Gtk.Button pair_button;
    private Gtk.Button cancel_button;
    private Gee.ArrayList<Candidate> candidates = new Gee.ArrayList<Candidate> ();
    private string link = "";
    private uint poll = 0;

    public PairDialog (Gtk.Window? parent, Backend backend) {
        Object (transient_for: parent, modal: true, backend: backend, title: _("Pair a Computer"));
    }

    construct {
        default_width = 460;

        finding = new Gtk.Spinner () {
            spinning = true,
            halign = CENTER
        };
        none_label = new Gtk.Label (_("No other computer of yours that runs Oculus Desktop is on your tailnet right now.")) {
            wrap = true,
            xalign = 0,
            visible = false
        };
        none_label.add_css_class (Granite.CssClass.DIM);
        list = new Gtk.ListBox () {
            overflow = HIDDEN,
            selection_mode = SINGLE,
            visible = false
        };
        list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        list.add_css_class (Granite.STYLE_CLASS_CARD);
        list.add_css_class (Granite.STYLE_CLASS_ROUNDED);
        list.row_selected.connect (() => pair_button.sensitive = list.get_selected_row () != null);

        var intro = new Granite.HeaderLabel (_("Pair a Computer")) {
            size = H3,
            secondary_text = _("Choose a computer signed in to your Tailscale account. You'll confirm with a number and your password on both.")
        };
        var choose = new Gtk.Box (VERTICAL, 12);
        choose.append (intro);
        choose.append (finding);
        choose.append (none_label);
        choose.append (list);

        number_label = new Gtk.Label ("") {
            halign = CENTER
        };
        number_label.add_css_class ("title-1");
        number_label.add_css_class ("numeric");
        waiting_label = new Gtk.Label ("") {
            wrap = true,
            max_width_chars = 40,
            justify = CENTER
        };
        failure_label = new Gtk.Label ("") {
            wrap = true,
            max_width_chars = 40,
            visible = false
        };
        failure_label.add_css_class (Granite.CssClass.ERROR);
        var number_box = new Gtk.Box (VERTICAL, 12) {
            margin_top = 12,
            margin_bottom = 12
        };
        number_box.append (waiting_label);
        number_box.append (number_label);
        number_box.append (new Gtk.Spinner () { spinning = true });
        number_box.append (failure_label);

        stack = new Gtk.Stack ();
        stack.add_named (choose, "choose");
        stack.add_named (number_box, "number");

        var content = get_content_area () as Gtk.Box;
        stack.margin_top = 12;
        stack.margin_bottom = 12;
        stack.margin_start = 18;
        stack.margin_end = 18;
        content.append (stack);

        cancel_button = (Gtk.Button) add_button (_("Cancel"), Gtk.ResponseType.CANCEL);
        pair_button = (Gtk.Button) add_button (_("Pair"), Gtk.ResponseType.APPLY);
        pair_button.add_css_class (Granite.CssClass.SUGGESTED);
        pair_button.sensitive = false;
        response.connect (on_response);
        close_request.connect (() => {
            stop ();
            return false;
        });
        find.begin ();
    }

    private async void find () {
        try {
            candidates = yield backend.get_candidates ();
        } catch (GLib.Error e) {
            warning ("%s", e.message);
        }
        finding.visible = false;
        none_label.visible = candidates.size == 0;
        list.visible = candidates.size > 0;
        foreach (var candidate in candidates) {
            var title = new Gtk.Label (candidate.name) {
                halign = START,
                xalign = 0
            };
            var detail = new Gtk.Label (os_label (candidate.os)) {
                halign = START,
                xalign = 0
            };
            detail.add_css_class (Granite.CssClass.DIM);
            detail.add_css_class (Granite.STYLE_CLASS_SMALL_LABEL);
            var box = new Gtk.Box (VERTICAL, 2);
            box.append (title);
            box.append (detail);
            list.append (box);
        }
        if (candidates.size == 1) {
            list.select_row (list.get_row_at_index (0));
        }
    }

    private static string os_label (string os) {
        switch (os) {
            case "linux":
                return _("Linux computer");
            case "windows":
                return _("Windows computer");
            case "macOS":
                return _("Mac");
            default:
                return _("Computer");
        }
    }

    private void stop () {
        if (poll != 0) {
            Source.remove (poll);
            poll = 0;
        }
        if (link != "") {
            backend.cancel_pairing.begin (link);
            link = "";
        }
    }

    private void on_response (int id) {
        if (id == Gtk.ResponseType.APPLY && stack.visible_child_name == "choose") {
            var row = list.get_selected_row ();
            if (row != null) {
                start.begin (candidates[row.get_index ()]);
            }
            return;
        }
        stop ();
        destroy ();
    }

    private async void start (Candidate candidate) {
        pair_button.sensitive = false;
        try {
            var started = yield backend.pair (candidate.id);
            link = started.link;
            show_number (candidate.name, started.number);
            poll = Timeout.add_seconds (2, () => {
                check.begin (candidate.name);
                return Source.CONTINUE;
            });
        } catch (GLib.Error e) {
            show_failure (e.message);
        }
    }

    // Also used to show the dialog's states without a computer on the other end
    public void show_number (string name, string number) {
        pair_button.visible = false;
        waiting_label.label = _("Open Settings on %s and type this number when it asks:").printf (name);
        number_label.label = "%s %s".printf (number[0:3], number[3:6]);
        stack.visible_child_name = "number";
    }

    private void show_failure (string message) {
        stack.visible_child_name = "number";
        pair_button.visible = false;
        failure_label.label = message;
        failure_label.visible = true;
        cancel_button.label = _("Close");
    }

    private async void check (string name) {
        if (link == "") {
            return;
        }
        try {
            var progress = yield backend.get_pairing (link);
            if (progress.state == "done") {
                link = "";
                stop ();
                destroy ();
            } else if (progress.state == "failed") {
                link = "";
                show_failure (progress.reason != "" ? progress.reason : _("%s did not pair.").printf (name));
            }
        } catch (GLib.Error e) {
            debug ("%s", e.message);
        }
    }
}
