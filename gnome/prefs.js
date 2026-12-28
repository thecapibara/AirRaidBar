import Adw from 'gi://Adw';
import Gtk from 'gi://Gtk';
import Gio from 'gi://Gio';
import {ExtensionPreferences} from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

import {flattenRegions, filterRegions} from './logic.js';

export default class UAAirRaidPreferences extends ExtensionPreferences {
    fillPreferencesWindow(window) {
        const settings = this.getSettings();
        const page = new Adw.PreferencesPage({
            title: 'UA Air Raid Alert',
            icon_name: 'preferences-system-notifications-symbolic',
        });

        // Location group
        const locGroup = new Adw.PreferencesGroup({
            title: 'Локація',
            description: 'Оберіть область, район або громаду України',
        });
        const currentRow = new Adw.ActionRow({
            title: 'Обрана локація',
            subtitle: this._formatSelected(settings),
        });
        locGroup.add(currentRow);

        const searchEntry = new Gtk.SearchEntry({
            placeholder_text: 'Пошук області, району або громади…',
            margin_top: 8,
            margin_bottom: 4,
        });
        locGroup.add(searchEntry);

        const listBox = new Gtk.ListBox({
            selection_mode: Gtk.SelectionMode.SINGLE,
            css_classes: ['boxed-list'],
        });
        const scrolled = new Gtk.ScrolledWindow({
            min_content_height: 180,
            max_content_height: 240,
            child: listBox,
        });
        locGroup.add(scrolled);

        const allRegions = this._loadRegions();
        const renderList = query => {
            let child = listBox.get_first_child();
            while (child) {
                const next = child.get_next_sibling();
                listBox.remove(child);
                child = next;
            }
            const matches = filterRegions(allRegions, query, 30);
            for (const item of matches) {
                const row = new Adw.ActionRow({
                    title: item.label,
                    subtitle: `ID ${item.id}`,
                    activatable: true,
                });
                row.connect('activated', () => {
                    settings.set_string('region-name', item.name);
                    settings.set_string('region-oblast', item.parentOblast || '');
                    settings.set_string('region-id', String(item.id));
                    currentRow.subtitle = this._formatSelected(settings);
                });
                listBox.append(row);
            }
        };
        searchEntry.connect('search-changed', () => renderList(searchEntry.text));
        renderList('');
        page.add(locGroup);

        // General group
        const generalGroup = new Adw.PreferencesGroup({title: 'Загальні'});
        const pollRow = new Adw.SpinRow({
            title: 'Інтервал опитування (сек)',
            adjustment: new Gtk.Adjustment({lower: 10, upper: 60, step_increment: 5, page_increment: 10}),
        });
        settings.bind('poll-interval', pollRow, 'value', Gio.SettingsBindFlags.DEFAULT);
        generalGroup.add(pollRow);

        const durRow = new Adw.SwitchRow({
            title: 'Показувати тривалість у панелі',
            subtitle: 'Рахується локально без додаткових запитів до API',
        });
        settings.bind('show-duration', durRow, 'active', Gio.SettingsBindFlags.DEFAULT);
        generalGroup.add(durRow);

        const notifyRow = new Adw.SwitchRow({title: 'Системні сповіщення'});
        settings.bind('notify-enabled', notifyRow, 'active', Gio.SettingsBindFlags.DEFAULT);
        generalGroup.add(notifyRow);

        const soundRow = new Adw.SwitchRow({title: 'Звукові сигнали'});
        settings.bind('sound-enabled', soundRow, 'active', Gio.SettingsBindFlags.DEFAULT);
        generalGroup.add(soundRow);
        page.add(generalGroup);

        // Custom sounds group
        const soundGroup = new Adw.PreferencesGroup({
            title: 'Власні звуки',
            description: 'Залиште порожнім для вбудованих WAV-сигналів',
        });
        for (const [key, title] of [
            ['sound-red-path', 'Червона тривога'],
            ['sound-yellow-path', 'Жовта тривога'],
            ['sound-clear-path', 'Відбій тривоги'],
        ]) {
            const row = new Adw.ActionRow({
                title,
                subtitle: settings.get_string(key) || 'Вбудований сигнал',
            });
            const pickBtn = new Gtk.Button({
                label: 'Обрати',
                valign: Gtk.Align.CENTER,
            });
            pickBtn.connect('clicked', () => {
                const dialog = new Gtk.FileDialog({title: `Обрати звук: ${title}`});
                dialog.open(window, null, (dlg, res) => {
                    try {
                        const file = dlg.open_finish(res);
                        const path = file?.get_path() || '';
                        settings.set_string(key, path);
                        row.subtitle = path || 'Вбудований сигнал';
                    } catch (_e) {}
                });
            });
            const clearBtn = new Gtk.Button({
                label: 'Скинути',
                valign: Gtk.Align.CENTER,
            });
            clearBtn.connect('clicked', () => {
                settings.set_string(key, '');
                row.subtitle = 'Вбудований сигнал';
            });
            row.add_suffix(pickBtn);
            row.add_suffix(clearBtn);
            soundGroup.add(row);
        }
        page.add(soundGroup);

        window.add(page);
    }

    _formatSelected(settings) {
        const name = settings.get_string('region-name') || 'м. Київ';
        const oblast = settings.get_string('region-oblast') || '';
        const id = settings.get_string('region-id') || '31';
        return oblast ? `${name} · ${oblast} [ID ${id}]` : `${name} [ID ${id}]`;
    }

    _loadRegions() {
        try {
            const file = this.dir.get_child('regions_snapshot.json');
            const [ok, bytes] = file.load_contents(null);
            if (ok && bytes) {
                const text = new TextDecoder('utf-8').decode(bytes);
                return flattenRegions(JSON.parse(text));
            }
        } catch (_e) {}
        return [];
    }
}
