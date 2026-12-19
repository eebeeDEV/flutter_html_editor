import '../editor_strings.dart';

/// The editor's texts in French.
class PureEditorStringsFr extends PureEditorStrings {
  const PureEditorStringsFr();

  @override
  String get cancel => 'Annuler';
  @override
  String get apply => 'Appliquer';
  @override
  String get save => 'Enregistrer';
  @override
  String get insert => 'Insérer';
  @override
  String get defaultOption => 'Par défaut';
  @override
  String get none => 'Aucun';
  @override
  String get hideKeyboard => 'Masquer le clavier';
  @override
  String get showAllTools => 'Afficher tous les outils';
  @override
  String get collapseToolbar => "Réduire la barre d'outils";
  @override
  String get undo => 'Annuler';
  @override
  String get redo => 'Rétablir';
  @override
  String get font => 'Police';
  @override
  String get fontSize => 'Taille de police';
  @override
  String get bold => 'Gras';
  @override
  String get italic => 'Italique';
  @override
  String get underline => 'Souligné';
  @override
  String get strikethrough => 'Barré';
  @override
  String get superscript => 'Exposant';
  @override
  String get subscript => 'Indice';
  @override
  String get inlineCode => 'Code en ligne';
  @override
  String get bulletedList => 'Liste à puces';
  @override
  String get numberedList => 'Liste numérotée';
  @override
  String get quote => 'Citation';
  @override
  String get checklist => 'Liste de tâches';
  @override
  String get horizontalLine => 'Ligne horizontale';
  @override
  String get decreaseIndent => 'Diminuer le retrait';
  @override
  String get increaseIndent => 'Augmenter le retrait';
  @override
  String get link => 'Lien';
  @override
  String get insertImage => 'Insérer une image';
  @override
  String get editImage => "Modifier l'image";
  @override
  String get clearFormatting => 'Effacer la mise en forme';
  @override
  String get find => 'Rechercher';
  @override
  String get findAndReplace => 'Rechercher et remplacer';
  @override
  String get textStyle => 'Style de texte';
  @override
  String get normalText => 'Texte normal';
  @override
  String heading(int level) => 'Titre $level';
  @override
  String get codeBlock => 'Bloc de code';
  @override
  String get caption => 'Légende';
  @override
  String get table => 'Tableau';
  @override
  String get image => 'Image';
  @override
  String get mixed => 'Mixte';
  @override
  String get textColour => 'Couleur du texte';
  @override
  String get highlight => 'Surlignage';
  @override
  String get defaultColour => 'Couleur par défaut';
  @override
  String get noHighlight => 'Aucun surlignage';
  @override
  String get noColour => 'Aucune couleur';
  @override
  String get alignment => 'Alignement';
  @override
  String get alignLeft => 'Aligner à gauche';
  @override
  String get center => 'Centrer';
  @override
  String get alignRight => 'Aligner à droite';
  @override
  String get justify => 'Justifier';

  @override
  String get rightToLeft => 'Texte de droite à gauche';
  @override
  String get insertTable => 'Insérer un tableau';
  @override
  String tableSize(int rows, int columns) => 'Tableau $rows × $columns';
  @override
  String get insertRowAbove => 'Insérer une ligne au-dessus';
  @override
  String get insertRowBelow => 'Insérer une ligne en dessous';
  @override
  String get insertColumnLeft => 'Insérer une colonne à gauche';
  @override
  String get insertColumnRight => 'Insérer une colonne à droite';
  @override
  String get deleteRow => 'Supprimer la ligne';
  @override
  String get deleteColumn => 'Supprimer la colonne';
  @override
  String get mergeCells => 'Fusionner les cellules';
  @override
  String get splitCell => 'Fractionner la cellule';
  @override
  String get cellColour => 'Couleur de cellule';
  @override
  String get verticalAlignment => 'Alignement vertical';
  @override
  String get alignTop => 'Haut';
  @override
  String get alignMiddle => 'Milieu';
  @override
  String get alignBottom => 'Bas';
  @override
  String get cellPadding => 'Marge intérieure';
  @override
  String get paddingSmall => 'Petite';
  @override
  String get paddingMedium => 'Moyenne';
  @override
  String get paddingLarge => 'Grande';
  @override
  String get paddingExtraLarge => 'Très grande';
  @override
  String get borders => 'Bordures';
  @override
  String get borderThin => 'Fine';
  @override
  String get borderMedium => 'Moyenne';
  @override
  String get borderThick => 'Épaisse';
  @override
  String get corners => 'Coins';
  @override
  String get squareCorners => 'Coins droits';
  @override
  String roundCorners(int pixels) => 'Coins de $pixels px';
  @override
  String get headerRow => "Ligne d'en-tête";
  @override
  String get deleteTable => 'Supprimer le tableau';
  @override
  String get addLink => 'Ajouter un lien';
  @override
  String get editLink => 'Modifier le lien';
  @override
  String get linkAddress => 'Adresse';
  @override
  String get removeLink => 'Supprimer le lien';
  @override
  String get enterLinkAddress => 'Saisissez une URL';
  @override
  String get linkNotAllowed => "Ce type de lien n'est pas autorisé";
  @override
  String get imageAddress => "Adresse de l'image";
  @override
  String get picture => 'Image';
  @override
  String get useAddressInstead => 'Utiliser une adresse';
  @override
  String get chooseFile => 'Choisir un fichier…';
  @override
  String get imageDescription => 'Description (texte alternatif)';
  @override
  String get imageDescriptionHint =>
      "Ce que montre l'image, pour les lecteurs d'écran";
  @override
  String get imageCantLoad => "L'image ne peut pas être chargée";
  @override
  String get embeddedImage => 'Image intégrée';
  @override
  String get enterImageAddress => "Saisissez l'adresse d'une image";
  @override
  String get imageAddressNotAllowed => "Ce type d'adresse n'est pas autorisé";
  @override
  String get unsupportedImageFile =>
      "Ce fichier n'est pas une image prise en charge";
  @override
  String get wrapTextPictureLeft => 'Habiller le texte, image à gauche';
  @override
  String get wrapTextPictureRight => 'Habiller le texte, image à droite';
  @override
  String get stopWrapping => 'Ne plus habiller le texte';
  @override
  String get deleteImage => "Supprimer l'image";
  @override
  String get imageCantShow => "Impossible d'afficher l'image";
  @override
  String get findHint => 'Rechercher';
  @override
  String get replaceHint => 'Remplacer par';
  @override
  String get showReplace => 'Remplacer';
  @override
  String get hideReplace => 'Masquer le remplacement';
  @override
  String get matchCase => 'Respecter la casse';
  @override
  String get wholeWord => 'Mot entier';
  @override
  String get previousMatch => 'Précédent';
  @override
  String get nextMatch => 'Suivant';
  @override
  String get close => 'Fermer';
  @override
  String get replaceOne => 'Remplacer';
  @override
  String get replaceAll => 'Tout';
  @override
  String get noResults => 'Aucun résultat';
  @override
  String matchPosition(int current, int count) => '$current sur $count';
  @override
  String replaced(int count) =>
      count == 1 ? '1 remplacement' : '$count remplacements';
}
