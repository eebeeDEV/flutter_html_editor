import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'strings/editor_strings_de.dart';
import 'strings/editor_strings_es.dart';
import 'strings/editor_strings_fr.dart';
import 'strings/editor_strings_it.dart';
import 'strings/editor_strings_nl.dart';

export 'strings/editor_strings_de.dart';
export 'strings/editor_strings_es.dart';
export 'strings/editor_strings_fr.dart';
export 'strings/editor_strings_it.dart';
export 'strings/editor_strings_nl.dart';

/// Every text the editor shows: toolbar tooltips and menus, the find bar,
/// the picture bar and the link and image dialogs.
///
/// English ([PureEditorStringsEn]) is used unless the app provides
/// others, in one of two ways:
///
/// * Add [PureEditorStrings.delegate] to the app's `localizationsDelegates`:
///   it picks the editor's own translations (English, Dutch, French,
///   German, Spanish, Italian) from the app's locale.
/// * Or put an [PureEditorStringsScope] above the editor and its toolbar, with
///   a class of the app's own: extend [PureEditorStringsEn] to change a
///   few texts, or implement [PureEditorStrings] for a whole language (the
///   compiler then lists every text still missing).
///
/// The text field's own menu (Cut, Copy, Paste) comes from Flutter's
/// `MaterialLocalizations`, as in any Flutter app.
abstract class PureEditorStrings {
  const PureEditorStrings();

  /// The strings for [context]: from the nearest [PureEditorStringsScope],
  /// else from the app's localizations ([delegate]), else English.
  static PureEditorStrings of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PureEditorStringsScope>()
          ?.strings ??
      Localizations.of<PureEditorStrings>(context, PureEditorStrings) ??
      const PureEditorStringsEn();

  /// For `MaterialApp.localizationsDelegates`: the editor's own
  /// translations, chosen by the app's locale (English otherwise).
  static const LocalizationsDelegate<PureEditorStrings> delegate =
      _PureEditorStringsDelegate();

  /// The editor's own translations, by language code.
  static const Map<String, PureEditorStrings> builtIn = {
    'en': PureEditorStringsEn(),
    'nl': PureEditorStringsNl(),
    'fr': PureEditorStringsFr(),
    'de': PureEditorStringsDe(),
    'es': PureEditorStringsEs(),
    'it': PureEditorStringsIt(),
  };

  // Shared.
  String get cancel;
  String get apply;
  String get save;
  String get insert;

  /// A menu choice that removes the setting (font, size, cell padding).
  String get defaultOption;
  String get none;

  // Toolbar.
  String get hideKeyboard;
  String get showAllTools;
  String get collapseToolbar;
  String get undo;
  String get redo;
  String get font;
  String get fontSize;
  String get bold;
  String get italic;
  String get underline;
  String get strikethrough;
  String get superscript;
  String get subscript;
  String get inlineCode;
  String get bulletedList;
  String get numberedList;
  String get quote;
  String get checklist;
  String get horizontalLine;
  String get decreaseIndent;
  String get increaseIndent;
  String get link;
  String get insertImage;
  String get editImage;
  String get clearFormatting;
  String get find;
  String get findAndReplace;

  // Text style menu.
  String get textStyle;
  String get normalText;
  String heading(int level);
  String get codeBlock;
  String get caption;
  String get table;
  String get image;

  /// The selection has several text styles.
  String get mixed;

  // Colours.
  String get textColour;
  String get highlight;
  String get defaultColour;
  String get noHighlight;
  String get noColour;

  // Alignment.
  String get alignment;
  String get alignLeft;
  String get center;
  String get alignRight;
  String get justify;
  String get rightToLeft;

  // Tables.
  String get insertTable;

  /// The size picked in the insert-table grid.
  String tableSize(int rows, int columns);
  String get insertRowAbove;
  String get insertRowBelow;
  String get insertColumnLeft;
  String get insertColumnRight;
  String get deleteRow;
  String get deleteColumn;
  String get mergeCells;
  String get splitCell;
  String get cellColour;
  String get verticalAlignment;
  String get alignTop;
  String get alignMiddle;
  String get alignBottom;
  String get cellPadding;
  String get paddingSmall;
  String get paddingMedium;
  String get paddingLarge;
  String get paddingExtraLarge;
  String get borders;
  String get borderThin;
  String get borderMedium;
  String get borderThick;
  String get corners;
  String get squareCorners;
  String roundCorners(int pixels);
  String get headerRow;
  String get deleteTable;

  // Link dialog.
  String get addLink;
  String get editLink;
  String get linkAddress;
  String get removeLink;
  String get enterLinkAddress;
  String get linkNotAllowed;

  // Image dialog.
  String get imageAddress;
  String get picture;
  String get useAddressInstead;
  String get chooseFile;
  String get imageDescription;
  String get imageDescriptionHint;
  String get imageCantLoad;
  String get embeddedImage;
  String get enterImageAddress;
  String get imageAddressNotAllowed;
  String get unsupportedImageFile;

  // The bar over a selected picture.
  String get wrapTextPictureLeft;
  String get wrapTextPictureRight;
  String get stopWrapping;
  String get deleteImage;

  /// Shown in place of a picture that can't be loaded and has no
  /// description.
  String get imageCantShow;

  // Find bar.
  String get findHint;
  String get replaceHint;
  String get showReplace;
  String get hideReplace;
  String get matchCase;
  String get wholeWord;
  String get previousMatch;
  String get nextMatch;
  String get close;
  String get replaceOne;
  String get replaceAll;
  String get noResults;

  /// "2 of 5": the current match ([current] counts from 1).
  String matchPosition(int current, int count);
  String replaced(int count);
}

class PureEditorStringsEn extends PureEditorStrings {
  const PureEditorStringsEn();

  @override
  String get cancel => 'Cancel';
  @override
  String get apply => 'Apply';
  @override
  String get save => 'Save';
  @override
  String get insert => 'Insert';
  @override
  String get defaultOption => 'Default';
  @override
  String get none => 'None';

  @override
  String get hideKeyboard => 'Hide keyboard';
  @override
  String get showAllTools => 'Show all tools';
  @override
  String get collapseToolbar => 'Collapse toolbar';
  @override
  String get undo => 'Undo';
  @override
  String get redo => 'Redo';
  @override
  String get font => 'Font';
  @override
  String get fontSize => 'Font size';
  @override
  String get bold => 'Bold';
  @override
  String get italic => 'Italic';
  @override
  String get underline => 'Underline';
  @override
  String get strikethrough => 'Strikethrough';
  @override
  String get superscript => 'Superscript';
  @override
  String get subscript => 'Subscript';
  @override
  String get inlineCode => 'Inline code';
  @override
  String get bulletedList => 'Bulleted list';
  @override
  String get numberedList => 'Numbered list';
  @override
  String get quote => 'Quote';
  @override
  String get checklist => 'Checklist';
  @override
  String get horizontalLine => 'Horizontal line';
  @override
  String get decreaseIndent => 'Decrease indent';
  @override
  String get increaseIndent => 'Increase indent';
  @override
  String get link => 'Link';
  @override
  String get insertImage => 'Insert image';
  @override
  String get editImage => 'Edit image';
  @override
  String get clearFormatting => 'Clear formatting';
  @override
  String get find => 'Find';
  @override
  String get findAndReplace => 'Find and replace';

  @override
  String get textStyle => 'Text style';
  @override
  String get normalText => 'Normal text';
  @override
  String heading(int level) => 'Heading $level';
  @override
  String get codeBlock => 'Code block';
  @override
  String get caption => 'Caption';
  @override
  String get table => 'Table';
  @override
  String get image => 'Image';
  @override
  String get mixed => 'Mixed';

  @override
  String get textColour => 'Text colour';
  @override
  String get highlight => 'Highlight';
  @override
  String get defaultColour => 'Default colour';
  @override
  String get noHighlight => 'No highlight';
  @override
  String get noColour => 'No colour';

  @override
  String get alignment => 'Alignment';
  @override
  String get alignLeft => 'Align left';
  @override
  String get center => 'Center';
  @override
  String get alignRight => 'Align right';
  @override
  String get justify => 'Justify';

  @override
  String get rightToLeft => 'Right-to-left text';

  @override
  String get insertTable => 'Insert table';
  @override
  String tableSize(int rows, int columns) => '$rows × $columns table';
  @override
  String get insertRowAbove => 'Insert row above';
  @override
  String get insertRowBelow => 'Insert row below';
  @override
  String get insertColumnLeft => 'Insert column left';
  @override
  String get insertColumnRight => 'Insert column right';
  @override
  String get deleteRow => 'Delete row';
  @override
  String get deleteColumn => 'Delete column';
  @override
  String get mergeCells => 'Merge cells';
  @override
  String get splitCell => 'Split cell';
  @override
  String get cellColour => 'Cell colour';
  @override
  String get verticalAlignment => 'Vertical alignment';
  @override
  String get alignTop => 'Top';
  @override
  String get alignMiddle => 'Middle';
  @override
  String get alignBottom => 'Bottom';
  @override
  String get cellPadding => 'Cell padding';
  @override
  String get paddingSmall => 'Small';
  @override
  String get paddingMedium => 'Medium';
  @override
  String get paddingLarge => 'Large';
  @override
  String get paddingExtraLarge => 'Extra large';
  @override
  String get borders => 'Borders';
  @override
  String get borderThin => 'Thin';
  @override
  String get borderMedium => 'Medium';
  @override
  String get borderThick => 'Thick';
  @override
  String get corners => 'Corners';
  @override
  String get squareCorners => 'Square corners';
  @override
  String roundCorners(int pixels) => '${pixels}px corners';
  @override
  String get headerRow => 'Header row';
  @override
  String get deleteTable => 'Delete table';

  @override
  String get addLink => 'Add link';
  @override
  String get editLink => 'Edit link';
  @override
  String get linkAddress => 'Address';
  @override
  String get removeLink => 'Remove link';
  @override
  String get enterLinkAddress => 'Enter a URL';
  @override
  String get linkNotAllowed => 'This kind of link is not allowed';

  @override
  String get imageAddress => 'Image address';
  @override
  String get picture => 'Picture';
  @override
  String get useAddressInstead => 'Use an address instead';
  @override
  String get chooseFile => 'Choose file…';
  @override
  String get imageDescription => 'Description (alt text)';
  @override
  String get imageDescriptionHint =>
      'What the picture shows, for screen readers';
  @override
  String get imageCantLoad => "The picture can't be loaded";
  @override
  String get embeddedImage => 'Embedded image';
  @override
  String get enterImageAddress => 'Enter an image address';
  @override
  String get imageAddressNotAllowed => 'This kind of address is not allowed';
  @override
  String get unsupportedImageFile => 'This file is not a supported picture';

  @override
  String get wrapTextPictureLeft => 'Wrap text, picture left';
  @override
  String get wrapTextPictureRight => 'Wrap text, picture right';
  @override
  String get stopWrapping => 'Stop wrapping text';
  @override
  String get deleteImage => 'Delete image';
  @override
  String get imageCantShow => "Image can't be shown";

  @override
  String get findHint => 'Find';
  @override
  String get replaceHint => 'Replace';
  @override
  String get showReplace => 'Replace';
  @override
  String get hideReplace => 'Hide replace';
  @override
  String get matchCase => 'Match case';
  @override
  String get wholeWord => 'Whole word';
  @override
  String get previousMatch => 'Previous';
  @override
  String get nextMatch => 'Next';
  @override
  String get close => 'Close';
  @override
  String get replaceOne => 'Replace';
  @override
  String get replaceAll => 'All';
  @override
  String get noResults => 'No results';
  @override
  String matchPosition(int current, int count) => '$current of $count';
  @override
  String replaced(int count) => 'Replaced $count';
}

/// Gives the editor, its toolbar and find bar below it [strings] instead
/// of the app's localizations. The link and image dialogs take them from
/// where they are opened, so they follow too.
class PureEditorStringsScope extends InheritedWidget {
  const PureEditorStringsScope({
    super.key,
    required this.strings,
    required super.child,
  });

  final PureEditorStrings strings;

  @override
  bool updateShouldNotify(PureEditorStringsScope oldWidget) =>
      strings != oldWidget.strings;
}

class _PureEditorStringsDelegate
    extends LocalizationsDelegate<PureEditorStrings> {
  const _PureEditorStringsDelegate();

  // Every locale: one the editor doesn't know gets English, rather than
  // Flutter's warning that nothing loaded.
  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<PureEditorStrings> load(Locale locale) => SynchronousFuture(
    PureEditorStrings.builtIn[locale.languageCode] ??
        const PureEditorStringsEn(),
  );

  @override
  bool shouldReload(_PureEditorStringsDelegate old) => false;
}
