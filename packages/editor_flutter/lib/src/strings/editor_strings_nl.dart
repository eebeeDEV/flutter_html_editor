import '../editor_strings.dart';

/// The editor's texts in Dutch.
class PureEditorStringsNl extends PureEditorStrings {
  const PureEditorStringsNl();

  @override
  String get cancel => 'Annuleren';
  @override
  String get apply => 'Toepassen';
  @override
  String get save => 'Opslaan';
  @override
  String get insert => 'Invoegen';
  @override
  String get defaultOption => 'Standaard';
  @override
  String get none => 'Geen';
  @override
  String get hideKeyboard => 'Toetsenbord verbergen';
  @override
  String get showAllTools => 'Alle knoppen tonen';
  @override
  String get collapseToolbar => 'Werkbalk inklappen';
  @override
  String get undo => 'Ongedaan maken';
  @override
  String get redo => 'Opnieuw';
  @override
  String get font => 'Lettertype';
  @override
  String get fontSize => 'Tekengrootte';
  @override
  String get bold => 'Vet';
  @override
  String get italic => 'Cursief';
  @override
  String get underline => 'Onderstrepen';
  @override
  String get strikethrough => 'Doorhalen';
  @override
  String get superscript => 'Superscript';
  @override
  String get subscript => 'Subscript';
  @override
  String get inlineCode => 'Code in tekst';
  @override
  String get bulletedList => 'Opsomming';
  @override
  String get numberedList => 'Genummerde lijst';
  @override
  String get quote => 'Citaat';
  @override
  String get checklist => 'Checklist';
  @override
  String get horizontalLine => 'Horizontale lijn';
  @override
  String get decreaseIndent => 'Inspringing verkleinen';
  @override
  String get increaseIndent => 'Inspringing vergroten';
  @override
  String get link => 'Link';
  @override
  String get insertImage => 'Afbeelding invoegen';
  @override
  String get editImage => 'Afbeelding bewerken';
  @override
  String get clearFormatting => 'Opmaak wissen';
  @override
  String get find => 'Zoeken';
  @override
  String get findAndReplace => 'Zoeken en vervangen';
  @override
  String get textStyle => 'Tekststijl';
  @override
  String get normalText => 'Normale tekst';
  @override
  String heading(int level) => 'Kop $level';
  @override
  String get codeBlock => 'Codeblok';
  @override
  String get caption => 'Bijschrift';
  @override
  String get table => 'Tabel';
  @override
  String get image => 'Afbeelding';
  @override
  String get mixed => 'Gemengd';
  @override
  String get textColour => 'Tekstkleur';
  @override
  String get highlight => 'Markeren';
  @override
  String get defaultColour => 'Standaardkleur';
  @override
  String get noHighlight => 'Geen markering';
  @override
  String get noColour => 'Geen kleur';
  @override
  String get alignment => 'Uitlijning';
  @override
  String get alignLeft => 'Links uitlijnen';
  @override
  String get center => 'Centreren';
  @override
  String get alignRight => 'Rechts uitlijnen';
  @override
  String get justify => 'Uitvullen';

  @override
  String get rightToLeft => 'Tekst van rechts naar links';
  @override
  String get insertTable => 'Tabel invoegen';
  @override
  String tableSize(int rows, int columns) => 'Tabel van $rows × $columns';
  @override
  String get insertRowAbove => 'Rij erboven invoegen';
  @override
  String get insertRowBelow => 'Rij eronder invoegen';
  @override
  String get insertColumnLeft => 'Kolom links invoegen';
  @override
  String get insertColumnRight => 'Kolom rechts invoegen';
  @override
  String get deleteRow => 'Rij verwijderen';
  @override
  String get deleteColumn => 'Kolom verwijderen';
  @override
  String get mergeCells => 'Cellen samenvoegen';
  @override
  String get splitCell => 'Cel splitsen';
  @override
  String get cellColour => 'Celkleur';
  @override
  String get verticalAlignment => 'Verticale uitlijning';
  @override
  String get alignTop => 'Boven';
  @override
  String get alignMiddle => 'Midden';
  @override
  String get alignBottom => 'Onder';
  @override
  String get cellPadding => 'Celmarge';
  @override
  String get paddingSmall => 'Klein';
  @override
  String get paddingMedium => 'Middel';
  @override
  String get paddingLarge => 'Groot';
  @override
  String get paddingExtraLarge => 'Extra groot';
  @override
  String get borders => 'Randen';
  @override
  String get borderThin => 'Dun';
  @override
  String get borderMedium => 'Middel';
  @override
  String get borderThick => 'Dik';
  @override
  String get corners => 'Hoeken';
  @override
  String get squareCorners => 'Rechte hoeken';
  @override
  String roundCorners(int pixels) => 'Hoeken van ${pixels}px';
  @override
  String get headerRow => 'Koprij';
  @override
  String get deleteTable => 'Tabel verwijderen';
  @override
  String get addLink => 'Link toevoegen';
  @override
  String get editLink => 'Link bewerken';
  @override
  String get linkAddress => 'Adres';
  @override
  String get removeLink => 'Link verwijderen';
  @override
  String get enterLinkAddress => 'Vul een adres in';
  @override
  String get linkNotAllowed => 'Dit soort link is niet toegestaan';
  @override
  String get imageAddress => 'Adres van de afbeelding';
  @override
  String get picture => 'Afbeelding';
  @override
  String get useAddressInstead => 'Een adres gebruiken';
  @override
  String get chooseFile => 'Bestand kiezen…';
  @override
  String get imageDescription => 'Beschrijving (alt-tekst)';
  @override
  String get imageDescriptionHint =>
      'Wat de afbeelding toont, voor schermlezers';
  @override
  String get imageCantLoad => 'De afbeelding kan niet worden geladen';
  @override
  String get embeddedImage => 'Ingesloten afbeelding';
  @override
  String get enterImageAddress => 'Vul het adres van een afbeelding in';
  @override
  String get imageAddressNotAllowed => 'Dit soort adres is niet toegestaan';
  @override
  String get unsupportedImageFile =>
      'Dit bestand is geen ondersteunde afbeelding';
  @override
  String get wrapTextPictureLeft => 'Tekst eromheen, afbeelding links';
  @override
  String get wrapTextPictureRight => 'Tekst eromheen, afbeelding rechts';
  @override
  String get stopWrapping => 'Tekst niet meer eromheen';
  @override
  String get deleteImage => 'Afbeelding verwijderen';
  @override
  String get imageCantShow => 'Afbeelding kan niet worden getoond';
  @override
  String get findHint => 'Zoeken';
  @override
  String get replaceHint => 'Vervangen door';
  @override
  String get showReplace => 'Vervangen';
  @override
  String get hideReplace => 'Vervangen verbergen';
  @override
  String get matchCase => 'Hoofdlettergevoelig';
  @override
  String get wholeWord => 'Heel woord';
  @override
  String get previousMatch => 'Vorige';
  @override
  String get nextMatch => 'Volgende';
  @override
  String get close => 'Sluiten';
  @override
  String get replaceOne => 'Vervangen';
  @override
  String get replaceAll => 'Alle';
  @override
  String get noResults => 'Geen resultaten';
  @override
  String matchPosition(int current, int count) => '$current van $count';
  @override
  String replaced(int count) => '$count vervangen';
}
