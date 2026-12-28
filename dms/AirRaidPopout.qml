import QtQuick
import qs.Common
import qs.Widgets
import qs.DCommon.Widgets
import "./AirRaidLogic.js" as Logic

Item {
    id: root

    required property var widget
    property var closePopout: null

    property bool pickerOpen: false
    property var allRegions: []
    property var filteredRegions: []
    property string searchQuery: ""
    property bool regionsLoading: false

    width: parent ? parent.width : 360
    implicitHeight: contentCol.implicitHeight + Theme.spacingM * 2

    function applyFilter() {
        const q = searchQuery.trim().toLowerCase();
        const out = [];
        const limit = 25;
        for (let i = 0; i < allRegions.length; i++) {
            const item = allRegions[i];
            if (q === "" || item.searchKey.indexOf(q) !== -1 || item.id === q) {
                out.push(item);
                if (out.length >= limit)
                    break;
            }
        }
        filteredRegions = out;
    }

    function loadRegionsJson(url, onFail) {
        regionsLoading = true;
        const xhr = new XMLHttpRequest();
        xhr.open("GET", url);
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            regionsLoading = false;
            if (xhr.status === 200 || (xhr.status === 0 && xhr.responseText.length > 0)) {
                try {
                    const parsed = JSON.parse(xhr.responseText);
                    const flat = Logic.flattenRegions(parsed);
                    if (flat.length > 0) {
                        allRegions = flat;
                        applyFilter();
                        return;
                    }
                } catch (e) {}
            }
            if (onFail)
                onFail();
        };
        xhr.send();
    }

    function ensureRegionsLoaded() {
        if (allRegions.length > 0 || regionsLoading)
            return;
        const fallbackUrl = Qt.resolvedUrl("regions_snapshot.json");
        loadRegionsJson("https://siren.pp.ua/api/v3/regions", function () {
            loadRegionsJson(fallbackUrl, null);
        });
    }

    Column {
        id: contentCol
        width: parent.width - Theme.spacingM * 2
        x: Theme.spacingM
        y: Theme.spacingM
        spacing: Theme.spacingM

        // Header
        Row {
            width: parent.width
            spacing: Theme.spacingS

            DIcon {
                name: "notifications_active"
                size: Theme.iconSizeSmall
                color: Theme.primary
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                width: parent.width - Theme.iconSizeSmall - refreshBtn.width - Theme.spacingS * 2
                text: "Повітряна тривога"
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Font.Bold
                color: Theme.surfaceText
                anchors.verticalCenter: parent.verticalCenter
            }

            DButton {
                id: refreshBtn
                iconName: "refresh"
                buttonHeight: 30
                horizontalPadding: Theme.spacingS
                backgroundColor: Theme.surfaceContainerHighest
                textColor: Theme.surfaceText
                onClicked: root.widget.refreshAll()
            }
        }

        // Current status card
        Rectangle {
            width: parent.width
            height: statusCol.implicitHeight + Theme.spacingM * 2
            radius: Theme.cornerRadius
            color: Theme.surfaceContainerHigh

            Column {
                id: statusCol
                width: parent.width - Theme.spacingM * 2
                x: Theme.spacingM
                y: Theme.spacingM
                spacing: Theme.spacingS

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    Rectangle {
                        width: 14
                        height: 14
                        radius: 7
                        color: root.widget.statusColor
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Column {
                        width: parent.width - 14 - changeLocBtn.width - Theme.spacingS * 2
                        spacing: 2

                        StyledText {
                            width: parent.width
                            text: Logic.levelLabelUk(root.widget.alertLevel, root.widget.loading)
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.Bold
                            color: root.widget.statusColor
                            wrapMode: Text.WordWrap
                        }

                        StyledText {
                            width: parent.width
                            text: root.widget.regionName + (root.widget.regionOblast ? (" · " + root.widget.regionOblast) : "")
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceText
                            wrapMode: Text.WordWrap
                        }
                    }

                    DButton {
                        id: changeLocBtn
                        text: root.pickerOpen ? "Сховати" : "Змінити"
                        buttonHeight: 28
                        horizontalPadding: Theme.spacingS
                        backgroundColor: Theme.surfaceContainerHighest
                        textColor: Theme.surfaceText
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: {
                            root.pickerOpen = !root.pickerOpen;
                            if (root.pickerOpen)
                                root.ensureRegionsLoaded();
                        }
                    }
                }

                StyledText {
                    width: parent.width
                    text: Logic.levelDescUk(root.widget.alertLevel, root.widget.loading)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    wrapMode: Text.WordWrap
                }

                Row {
                    width: parent.width
                    spacing: Theme.spacingL
                    visible: root.widget.isAlertActive && root.widget.startedAtMs > 0

                    Column {
                        spacing: 2
                        StyledText {
                            text: "Початок"
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                        }
                        StyledText {
                            text: Logic.formatLocalTimeUk(root.widget.startedAtMs, root.widget.nowMs)
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.Bold
                            color: Theme.surfaceText
                        }
                    }

                    Column {
                        spacing: 2
                        StyledText {
                            text: "Тривалість"
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                        }
                        StyledText {
                            text: root.widget.durationText
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.Bold
                            color: Theme.surfaceText
                        }
                    }
                }

                Row {
                    width: parent.width
                    visible: root.widget.alertLevel === "clear" && root.widget.lastAllClearMs > 0
                    spacing: Theme.spacingS

                    StyledText {
                        text: "Останній відбій:"
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                    }
                    StyledText {
                        text: Logic.formatLocalTimeUk(root.widget.lastAllClearMs, root.widget.nowMs)
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Bold
                        color: Theme.surfaceText
                    }
                }

                StyledText {
                    width: parent.width
                    visible: root.widget.alertTypes && root.widget.alertTypes.length > 0
                    text: "Загрози: " + Logic.formatThreatsUk(root.widget.alertTypes)
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.widget.statusColor
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    width: parent.width
                    visible: root.widget.alertLevel === "offline" && root.widget.errorText !== ""
                    text: root.widget.errorText
                    font.pixelSize: Theme.fontSizeSmall
                    color: Logic.COLORS.red
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Collapsible location picker
        Column {
            width: parent.width
            spacing: Theme.spacingS
            visible: root.pickerOpen

            DTextField {
                id: regionSearchField
                width: parent.width
                placeholderText: "Пошук області, району або громади…"
                onTextChanged: {
                    root.searchQuery = text;
                    root.applyFilter();
                }
            }

            StyledText {
                visible: root.regionsLoading && root.allRegions.length === 0
                text: "Завантаження списку регіонів…"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
            }

            ListView {
                width: parent.width
                height: Math.min(180, contentHeight)
                clip: true
                spacing: 4
                model: root.filteredRegions

                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: pickRowCol.implicitHeight + Theme.spacingXS * 2
                    radius: Theme.cornerRadius
                    color: (modelData.id === root.widget.regionId)
                        ? Theme.withAlpha(Theme.primary, 0.2)
                        : (pickMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer)

                    Column {
                        id: pickRowCol
                        x: Theme.spacingS
                        y: Theme.spacingXS
                        width: parent.width - Theme.spacingS * 2
                        spacing: 1

                        StyledText {
                            width: parent.width
                            text: modelData.name
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: modelData.id === root.widget.regionId ? Font.Bold : Font.Normal
                            color: Theme.surfaceText
                            elide: Text.ElideRight
                        }

                        StyledText {
                            width: parent.width
                            visible: modelData.label !== modelData.name
                            text: modelData.label
                            font.pixelSize: Theme.fontSizeSmall - 2
                            color: Theme.surfaceVariantText
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: pickMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.widget.setRegion(modelData.id, modelData.name, modelData.parentOblast);
                            regionSearchField.text = "";
                            root.searchQuery = "";
                            root.pickerOpen = false;
                        }
                    }
                }
            }
        }

        // Ukraine-wide summary row
        Row {
            width: parent.width
            spacing: Theme.spacingS

            Rectangle {
                width: (parent.width - Theme.spacingS * 2) / 3
                height: redSumCol.implicitHeight + Theme.spacingS * 2
                radius: Theme.cornerRadius
                color: Theme.surfaceContainer

                Column {
                    id: redSumCol
                    x: Theme.spacingS
                    y: Theme.spacingS
                    spacing: 2
                    StyledText {
                        text: "Червоний"
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                    }
                    StyledText {
                        text: String(root.widget.redCount)
                        font.pixelSize: Theme.fontSizeLarge
                        font.weight: Font.Bold
                        color: Logic.COLORS.red
                    }
                }
            }

            Rectangle {
                width: (parent.width - Theme.spacingS * 2) / 3
                height: yellowSumCol.implicitHeight + Theme.spacingS * 2
                radius: Theme.cornerRadius
                color: Theme.surfaceContainer

                Column {
                    id: yellowSumCol
                    x: Theme.spacingS
                    y: Theme.spacingS
                    spacing: 2
                    StyledText {
                        text: "Жовтий"
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                    }
                    StyledText {
                        text: String(root.widget.yellowCount)
                        font.pixelSize: Theme.fontSizeLarge
                        font.weight: Font.Bold
                        color: Logic.COLORS.yellow
                    }
                }
            }

            Rectangle {
                width: (parent.width - Theme.spacingS * 2) / 3
                height: updCol.implicitHeight + Theme.spacingS * 2
                radius: Theme.cornerRadius
                color: Theme.surfaceContainer

                Column {
                    id: updCol
                    x: Theme.spacingS
                    y: Theme.spacingS
                    spacing: 2
                    StyledText {
                        text: "Оновлено"
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                    }
                    StyledText {
                        text: Logic.formatLocalTimeUk(root.widget.lastCheckedMs, root.widget.nowMs)
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.surfaceText
                    }
                }
            }
        }

        // Sound preview buttons
        StyledText {
            text: "Перевірка звуку та сповіщення"
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
        }

        Row {
            width: parent.width
            spacing: Theme.spacingS

            DButton {
                width: (parent.width - Theme.spacingS * 2) / 3
                buttonHeight: 32
                horizontalPadding: Theme.spacingS
                text: "Червоний"
                backgroundColor: Theme.surfaceContainerHigh
                textColor: Logic.COLORS.red
                onClicked: root.widget.testSignal("red")
            }

            DButton {
                width: (parent.width - Theme.spacingS * 2) / 3
                buttonHeight: 32
                horizontalPadding: Theme.spacingS
                text: "Жовтий"
                backgroundColor: Theme.surfaceContainerHigh
                textColor: Logic.COLORS.yellow
                onClicked: root.widget.testSignal("yellow")
            }

            DButton {
                width: (parent.width - Theme.spacingS * 2) / 3
                buttonHeight: 32
                horizontalPadding: Theme.spacingS
                text: "Відбій"
                backgroundColor: Theme.surfaceContainerHigh
                textColor: Logic.COLORS.clear
                onClicked: root.widget.testSignal("clear")
            }
        }

        StyledText {
            width: parent.width
            text: "Джерело: siren.pp.ua v3. Не є заміною офіційних сирен чи повідомлень цивільного захисту."
            font.pixelSize: Theme.fontSizeSmall - 1
            color: Theme.surfaceVariantText
            wrapMode: Text.WordWrap
        }
    }
}
