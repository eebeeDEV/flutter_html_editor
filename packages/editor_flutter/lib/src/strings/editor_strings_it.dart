import '../editor_strings.dart';

/// The editor's texts in Italian.
class PureEditorStringsIt extends PureEditorStrings {
  const PureEditorStringsIt();

  @override
  String get cancel => 'Annulla';
  @override
  String get apply => 'Applica';
  @override
  String get save => 'Salva';
  @override
  String get insert => 'Inserisci';
  @override
  String get defaultOption => 'Predefinito';
  @override
  String get none => 'Nessuno';
  @override
  String get hideKeyboard => 'Nascondi tastiera';
  @override
  String get showAllTools => 'Mostra tutti gli strumenti';
  @override
  String get collapseToolbar => 'Comprimi barra degli strumenti';
  @override
  String get undo => 'Annulla';
  @override
  String get redo => 'Ripeti';
  @override
  String get font => 'Carattere';
  @override
  String get fontSize => 'Dimensione carattere';
  @override
  String get bold => 'Grassetto';
  @override
  String get italic => 'Corsivo';
  @override
  String get underline => 'Sottolineato';
  @override
  String get strikethrough => 'Barrato';
  @override
  String get superscript => 'Apice';
  @override
  String get subscript => 'Pedice';
  @override
  String get inlineCode => 'Codice in linea';
  @override
  String get bulletedList => 'Elenco puntato';
  @override
  String get numberedList => 'Elenco numerato';
  @override
  String get quote => 'Citazione';
  @override
  String get checklist => 'Elenco di controllo';
  @override
  String get horizontalLine => 'Linea orizzontale';
  @override
  String get decreaseIndent => 'Riduci rientro';
  @override
  String get increaseIndent => 'Aumenta rientro';
  @override
  String get link => 'Link';
  @override
  String get insertImage => 'Inserisci immagine';
  @override
  String get editImage => 'Modifica immagine';
  @override
  String get clearFormatting => 'Cancella formattazione';
  @override
  String get find => 'Trova';
  @override
  String get findAndReplace => 'Trova e sostituisci';
  @override
  String get textStyle => 'Stile testo';
  @override
  String get normalText => 'Testo normale';
  @override
  String heading(int level) => 'Titolo $level';
  @override
  String get codeBlock => 'Blocco di codice';
  @override
  String get caption => 'Didascalia';
  @override
  String get table => 'Tabella';
  @override
  String get image => 'Immagine';
  @override
  String get mixed => 'Misto';
  @override
  String get textColour => 'Colore testo';
  @override
  String get highlight => 'Evidenziazione';
  @override
  String get defaultColour => 'Colore predefinito';
  @override
  String get noHighlight => 'Nessuna evidenziazione';
  @override
  String get noColour => 'Nessun colore';
  @override
  String get alignment => 'Allineamento';
  @override
  String get alignLeft => 'Allinea a sinistra';
  @override
  String get center => 'Centra';
  @override
  String get alignRight => 'Allinea a destra';
  @override
  String get justify => 'Giustifica';

  @override
  String get rightToLeft => 'Testo da destra a sinistra';
  @override
  String get insertTable => 'Inserisci tabella';
  @override
  String tableSize(int rows, int columns) => 'Tabella $rows × $columns';
  @override
  String get insertRowAbove => 'Inserisci riga sopra';
  @override
  String get insertRowBelow => 'Inserisci riga sotto';
  @override
  String get insertColumnLeft => 'Inserisci colonna a sinistra';
  @override
  String get insertColumnRight => 'Inserisci colonna a destra';
  @override
  String get deleteRow => 'Elimina riga';
  @override
  String get deleteColumn => 'Elimina colonna';
  @override
  String get mergeCells => 'Unisci celle';
  @override
  String get splitCell => 'Dividi cella';
  @override
  String get cellColour => 'Colore cella';
  @override
  String get verticalAlignment => 'Allineamento verticale';
  @override
  String get alignTop => 'In alto';
  @override
  String get alignMiddle => 'Al centro';
  @override
  String get alignBottom => 'In basso';
  @override
  String get cellPadding => 'Spaziatura interna';
  @override
  String get paddingSmall => 'Piccola';
  @override
  String get paddingMedium => 'Media';
  @override
  String get paddingLarge => 'Grande';
  @override
  String get paddingExtraLarge => 'Molto grande';
  @override
  String get borders => 'Bordi';
  @override
  String get borderThin => 'Sottile';
  @override
  String get borderMedium => 'Medio';
  @override
  String get borderThick => 'Spesso';
  @override
  String get corners => 'Angoli';
  @override
  String get squareCorners => 'Angoli retti';
  @override
  String roundCorners(int pixels) => 'Angoli da $pixels px';
  @override
  String get headerRow => 'Riga di intestazione';
  @override
  String get deleteTable => 'Elimina tabella';
  @override
  String get addLink => 'Aggiungi link';
  @override
  String get editLink => 'Modifica link';
  @override
  String get linkAddress => 'Indirizzo';
  @override
  String get removeLink => 'Rimuovi link';
  @override
  String get enterLinkAddress => 'Inserisci un URL';
  @override
  String get linkNotAllowed => 'Questo tipo di link non è consentito';
  @override
  String get imageAddress => "Indirizzo dell'immagine";
  @override
  String get picture => 'Immagine';
  @override
  String get useAddressInstead => 'Usa un indirizzo';
  @override
  String get chooseFile => 'Scegli file…';
  @override
  String get imageDescription => 'Descrizione (testo alternativo)';
  @override
  String get imageDescriptionHint =>
      "Cosa mostra l'immagine, per gli screen reader";
  @override
  String get imageCantLoad => "Impossibile caricare l'immagine";
  @override
  String get embeddedImage => 'Immagine incorporata';
  @override
  String get enterImageAddress => "Inserisci l'indirizzo di un'immagine";
  @override
  String get imageAddressNotAllowed =>
      'Questo tipo di indirizzo non è consentito';
  @override
  String get unsupportedImageFile => "Questo file non è un'immagine supportata";
  @override
  String get wrapTextPictureLeft => 'Testo attorno, immagine a sinistra';
  @override
  String get wrapTextPictureRight => 'Testo attorno, immagine a destra';
  @override
  String get stopWrapping => 'Disattiva testo attorno';
  @override
  String get deleteImage => 'Elimina immagine';
  @override
  String get imageCantShow => "Impossibile mostrare l'immagine";
  @override
  String get findHint => 'Trova';
  @override
  String get replaceHint => 'Sostituisci con';
  @override
  String get showReplace => 'Sostituisci';
  @override
  String get hideReplace => 'Nascondi sostituzione';
  @override
  String get matchCase => 'Maiuscole/minuscole';
  @override
  String get wholeWord => 'Parola intera';
  @override
  String get previousMatch => 'Precedente';
  @override
  String get nextMatch => 'Successivo';
  @override
  String get close => 'Chiudi';
  @override
  String get replaceOne => 'Sostituisci';
  @override
  String get replaceAll => 'Tutto';
  @override
  String get noResults => 'Nessun risultato';
  @override
  String matchPosition(int current, int count) => '$current di $count';
  @override
  String replaced(int count) =>
      count == 1 ? '1 sostituzione' : '$count sostituzioni';
}
