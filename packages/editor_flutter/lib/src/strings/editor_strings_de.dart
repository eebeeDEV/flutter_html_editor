import '../editor_strings.dart';

/// The editor's texts in German.
class PureEditorStringsDe extends PureEditorStrings {
  const PureEditorStringsDe();

  @override
  String get cancel => 'Abbrechen';
  @override
  String get apply => 'Übernehmen';
  @override
  String get save => 'Speichern';
  @override
  String get insert => 'Einfügen';
  @override
  String get defaultOption => 'Standard';
  @override
  String get none => 'Keine';
  @override
  String get hideKeyboard => 'Tastatur ausblenden';
  @override
  String get showAllTools => 'Alle Werkzeuge anzeigen';
  @override
  String get collapseToolbar => 'Symbolleiste einklappen';
  @override
  String get undo => 'Rückgängig';
  @override
  String get redo => 'Wiederholen';
  @override
  String get font => 'Schriftart';
  @override
  String get fontSize => 'Schriftgröße';
  @override
  String get bold => 'Fett';
  @override
  String get italic => 'Kursiv';
  @override
  String get underline => 'Unterstrichen';
  @override
  String get strikethrough => 'Durchgestrichen';
  @override
  String get superscript => 'Hochgestellt';
  @override
  String get subscript => 'Tiefgestellt';
  @override
  String get inlineCode => 'Code im Text';
  @override
  String get bulletedList => 'Aufzählung';
  @override
  String get numberedList => 'Nummerierte Liste';
  @override
  String get quote => 'Zitat';
  @override
  String get checklist => 'Checkliste';
  @override
  String get horizontalLine => 'Horizontale Linie';
  @override
  String get decreaseIndent => 'Einzug verkleinern';
  @override
  String get increaseIndent => 'Einzug vergrößern';
  @override
  String get link => 'Link';
  @override
  String get insertImage => 'Bild einfügen';
  @override
  String get editImage => 'Bild bearbeiten';
  @override
  String get clearFormatting => 'Formatierung löschen';
  @override
  String get find => 'Suchen';
  @override
  String get findAndReplace => 'Suchen und ersetzen';
  @override
  String get textStyle => 'Textstil';
  @override
  String get normalText => 'Normaler Text';
  @override
  String heading(int level) => 'Überschrift $level';
  @override
  String get codeBlock => 'Codeblock';
  @override
  String get caption => 'Bildunterschrift';
  @override
  String get table => 'Tabelle';
  @override
  String get image => 'Bild';
  @override
  String get mixed => 'Gemischt';
  @override
  String get textColour => 'Textfarbe';
  @override
  String get highlight => 'Hervorhebung';
  @override
  String get defaultColour => 'Standardfarbe';
  @override
  String get noHighlight => 'Keine Hervorhebung';
  @override
  String get noColour => 'Keine Farbe';
  @override
  String get alignment => 'Ausrichtung';
  @override
  String get alignLeft => 'Linksbündig';
  @override
  String get center => 'Zentriert';
  @override
  String get alignRight => 'Rechtsbündig';
  @override
  String get justify => 'Blocksatz';

  @override
  String get rightToLeft => 'Text von rechts nach links';
  @override
  String get insertTable => 'Tabelle einfügen';
  @override
  String tableSize(int rows, int columns) => 'Tabelle $rows × $columns';
  @override
  String get insertRowAbove => 'Zeile oberhalb einfügen';
  @override
  String get insertRowBelow => 'Zeile unterhalb einfügen';
  @override
  String get insertColumnLeft => 'Spalte links einfügen';
  @override
  String get insertColumnRight => 'Spalte rechts einfügen';
  @override
  String get deleteRow => 'Zeile löschen';
  @override
  String get deleteColumn => 'Spalte löschen';
  @override
  String get mergeCells => 'Zellen verbinden';
  @override
  String get splitCell => 'Zelle teilen';
  @override
  String get cellColour => 'Zellenfarbe';
  @override
  String get verticalAlignment => 'Vertikale Ausrichtung';
  @override
  String get alignTop => 'Oben';
  @override
  String get alignMiddle => 'Mitte';
  @override
  String get alignBottom => 'Unten';
  @override
  String get cellPadding => 'Zellenabstand';
  @override
  String get paddingSmall => 'Klein';
  @override
  String get paddingMedium => 'Mittel';
  @override
  String get paddingLarge => 'Groß';
  @override
  String get paddingExtraLarge => 'Sehr groß';
  @override
  String get borders => 'Rahmen';
  @override
  String get borderThin => 'Dünn';
  @override
  String get borderMedium => 'Mittel';
  @override
  String get borderThick => 'Dick';
  @override
  String get corners => 'Ecken';
  @override
  String get squareCorners => 'Eckig';
  @override
  String roundCorners(int pixels) => 'Ecken mit $pixels px';
  @override
  String get headerRow => 'Kopfzeile';
  @override
  String get deleteTable => 'Tabelle löschen';
  @override
  String get addLink => 'Link hinzufügen';
  @override
  String get editLink => 'Link bearbeiten';
  @override
  String get linkAddress => 'Adresse';
  @override
  String get removeLink => 'Link entfernen';
  @override
  String get enterLinkAddress => 'Geben Sie eine URL ein';
  @override
  String get linkNotAllowed => 'Diese Art von Link ist nicht erlaubt';
  @override
  String get imageAddress => 'Bildadresse';
  @override
  String get picture => 'Bild';
  @override
  String get useAddressInstead => 'Stattdessen eine Adresse verwenden';
  @override
  String get chooseFile => 'Datei auswählen…';
  @override
  String get imageDescription => 'Beschreibung (Alternativtext)';
  @override
  String get imageDescriptionHint => 'Was das Bild zeigt, für Screenreader';
  @override
  String get imageCantLoad => 'Das Bild kann nicht geladen werden';
  @override
  String get embeddedImage => 'Eingebettetes Bild';
  @override
  String get enterImageAddress => 'Geben Sie eine Bildadresse ein';
  @override
  String get imageAddressNotAllowed =>
      'Diese Art von Adresse ist nicht erlaubt';
  @override
  String get unsupportedImageFile => 'Diese Datei ist kein unterstütztes Bild';
  @override
  String get wrapTextPictureLeft => 'Textumbruch, Bild links';
  @override
  String get wrapTextPictureRight => 'Textumbruch, Bild rechts';
  @override
  String get stopWrapping => 'Textumbruch aus';
  @override
  String get deleteImage => 'Bild löschen';
  @override
  String get imageCantShow => 'Bild kann nicht angezeigt werden';
  @override
  String get findHint => 'Suchen';
  @override
  String get replaceHint => 'Ersetzen durch';
  @override
  String get showReplace => 'Ersetzen';
  @override
  String get hideReplace => 'Ersetzen ausblenden';
  @override
  String get matchCase => 'Groß-/Kleinschreibung beachten';
  @override
  String get wholeWord => 'Ganzes Wort';
  @override
  String get previousMatch => 'Vorheriger Treffer';
  @override
  String get nextMatch => 'Nächster Treffer';
  @override
  String get close => 'Schließen';
  @override
  String get replaceOne => 'Ersetzen';
  @override
  String get replaceAll => 'Alle';
  @override
  String get noResults => 'Keine Ergebnisse';
  @override
  String matchPosition(int current, int count) => '$current von $count';
  @override
  String replaced(int count) => '$count ersetzt';
}
