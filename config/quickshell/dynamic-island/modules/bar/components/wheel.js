.pragma library

// Mausrad/Touchpad einheitlich auswerten (Notch-Blaettern, Workspaces,
// Medienquelle, Tray, Listen).
//
// Qt 6.12 liefert unter Wayland pixelDelta auch fuer echte Mausraeder
// (unter Hyprland 15 je Rastung). Wer pixelDelta bevorzugt und durch 60
// teilt, braucht vier Rastungen fuer einen Schritt. Umgekehrt ist angleDelta
// nie 0 – auch das Touchpad bekommt es (Pixel x 12). Deshalb nicht am Wert,
// sondern an der Phase unterscheiden: nur Fingerscrollen (Touchpad) laeuft
// mit ScrollBegin/Update/End, Raeder kommen mit NoScrollPhase.

// Kommt das Ereignis von einem Touchpad (stufenloser Fingerzug)?
function isTouchpad(event) {
    return event.phase !== Qt.NoScrollPhase || (event.angleDelta.x === 0 && event.angleDelta.y === 0);
}

// Schritte eines Ereignisses auf einer Achse (angle/pixels der Achse):
// Rad 120 = eine Rastung = 1 (Hi-Res-Raeder liefern Teile davon, z. B.
// 8 x 15 – der Aufrufer summiert), Touchpad 60 px Zug = 1.
// Positiv = Rad nach oben bzw. nach links.
function steps(event, angle, pixels) {
    return isTouchpad(event) ? pixels / 60 : angle / 120;
}
