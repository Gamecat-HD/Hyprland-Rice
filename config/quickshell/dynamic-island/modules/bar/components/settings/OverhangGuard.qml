import QtQuick

// Workaround fuer Qt 6.12 (QQuickItemPrivate::effectivelyClipsEventHandlingChildren):
// Qt ueberspringt bei der Zeiger-Zustellung (Klick, Rad, Hover) ein Item samt
// Kindern, wenn der Punkt ausserhalb liegt und alle Kinder angeblich innerhalb
// liegen. Diese Pruefung rechnet falsch: das Ergebnis eines spaeteren
// Geschwisters ueberschreibt ein frueheres "ragt heraus". So galt etwa die
// Reihe VPN / No Sleep / Game-Mode als geschlossen (Game-Mode kommt zuletzt),
// und Klicks ins herausragende Kachel-Menue gingen an die Kachel darunter.
//
// Dieses Kind ragt immer heraus und zaehlt als Eingabe-Item (MouseArea): die
// Pruefung bricht beim Eltern-Item sofort mit "ragt heraus" ab, unabhaengig
// von der Reihenfolge. Unsichtbar – Layouts/Positioner ignorieren es, und es
// bekommt selbst nie Eingaben. Als direktes Kind jedes Items setzen, aus dem
// ein Menue (tiefer verschachtelt) herausragen kann.
MouseArea {
    visible: false
    x: -2
    y: -2
    width: 1
    height: 1
}
