/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// How a report's text compares, sorts and groups under its Collation.
#import "RDLLayoutEngine.h"
#import "RDLReport.h"
#import "RDLExpression.h"
#import <math.h>
#import "RDLTextAttributes.h"
#import "RDLMarkup.h"
#import "RDLCode.h"
#import "RDLParameterValues.h"
#import "RDLDataProvider.h"
#import "RDLLayoutInternal.h"

// Hiragana sit this far below the katakana read the same, from the first
// small a to the last small ke.
static const unichar kRDLFirstFoldedKana = 0x3041;
static const unichar kRDLLastFoldedKana = 0x3096;
static const unichar kRDLHiraganaToKatakana = 0x60;

// The locale a Collation orders text in, by the SQL Server collation name it
// starts with: Latin1_General is English, Finnish_Swedish_100 Finnish. nil for
// a name this does not know, which MS-RDL has fall back to the report's Language.
static NSString *RDLLocaleIdentifierOfCollation(NSString *collation) {
  static const char *const kRDLCollationLocales[][2] = {
    {"Albanian", "sq"},
    {"Amharic", "am"},
    {"Arabic", "ar"},
    {"Armenian", "hy"},
    {"Assamese", "as"},
    {"Azeri_Cyrillic", "az-Cyrl"},
    {"Azeri_Latin", "az-Latn"},
    {"Bashkir", "ba"},
    {"Bengali", "bn"},
    {"Bosnian_Cyrillic", "bs-Cyrl"},
    {"Bosnian_Latin", "bs-Latn"},
    {"Breton", "br"},
    {"Chinese_Hong_Kong_Stroke", "zh-HK"},
    {"Chinese_Macao", "zh-MO"},
    {"Chinese_Macao_Stroke", "zh-MO"},
    {"Chinese_PRC", "zh-CN"},
    {"Chinese_PRC_Stroke", "zh-CN"},
    {"Chinese_Simplified_Pinyin", "zh-Hans"},
    {"Chinese_Simplified_Stroke_Order", "zh-Hans"},
    {"Chinese_Taiwan_Bopomofo", "zh-TW"},
    {"Chinese_Taiwan_Stroke", "zh-TW"},
    {"Chinese_Traditional_Bopomofo", "zh-Hant"},
    {"Chinese_Traditional_Pinyin", "zh-Hant"},
    {"Chinese_Traditional_Stroke_Count", "zh-Hant"},
    {"Corsican", "co"},
    {"Croatian", "hr"},
    {"Cyrillic_General", "ru"},
    {"Czech", "cs"},
    {"Danish_Norwegian", "da"},
    {"Dari", "fa-AF"},
    {"Divehi", "dv"},
    {"Estonian", "et"},
    {"Finnish_Swedish", "fi"},
    {"French", "fr"},
    {"Frisian", "fy"},
    {"Georgian_Modern_Sort", "ka"},
    {"Georgian_Traditional", "ka"},
    {"German_PhoneBook", "de@collation=phonebook"},
    {"Greek", "el"},
    {"Hebrew", "he"},
    {"Hindi", "hi"},
    {"Hungarian", "hu"},
    {"Hungarian_Technical", "hu"},
    {"Icelandic", "is"},
    {"Indic_General", "hi"},
    {"Inuktitut", "iu"},
    {"Japanese", "ja"},
    {"Japanese_Bushu_Kakusu", "ja"},
    {"Japanese_Radical_Stroke", "ja"},
    {"Japanese_Unicode", "ja"},
    {"Japanese_XJIS", "ja"},
    {"Kazakh", "kk"},
    {"Khmer", "km"},
    {"Korean", "ko"},
    {"Korean_Wansung", "ko"},
    {"Korean_Wansung_Unicode", "ko"},
    {"Lao", "lo"},
    {"Latin1_General", "en"},
    {"Latvian", "lv"},
    {"Lithuanian", "lt"},
    {"Macedonian", "mk"},
    {"Macedonian_FYROM", "mk"},
    {"Maltese", "mt"},
    {"Maori", "mi"},
    {"Mapudungan", "arn"},
    {"Modern_Spanish", "es"},
    {"Mohawk", "moh"},
    {"Mongolian", "mn"},
    {"Nepali", "ne"},
    {"Norwegian", "nb"},
    {"Norwegian_Sami", "se"},
    {"Pashto", "ps"},
    {"Persian", "fa"},
    {"Polish", "pl"},
    {"Romanian", "ro"},
    {"Romansh", "rm"},
    {"Sami_Norway", "se"},
    {"Sami_Sweden_Finland", "se"},
    {"Serbian_Cyrillic", "sr-Cyrl"},
    {"Serbian_Latin", "sr-Latn"},
    {"Slovak", "sk"},
    {"Slovenian", "sl"},
    {"Swedish_Finnish_Sami", "sv"},
    {"Syriac", "syr"},
    {"Tamazight", "tzm"},
    {"Tatar", "tt"},
    {"Thai", "th"},
    {"Tibetan_PRC", "bo"},
    {"Traditional_Spanish", "es@collation=traditional"},
    {"Turkish", "tr"},
    {"Turkmen", "tk"},
    {"Uighur_PRC", "ug"},
    {"Ukrainian", "uk"},
    {"Upper_Sorbian", "hsb"},
    {"Urdu", "ur"},
    {"Uzbek_Latin", "uz-Latn"},
    {"Vietnamese", "vi"},
    {"Welsh", "cy"},
    {"Yakut", "sah"},
    {"Yi", "ii"}
  };
  NSString *found = nil;
  NSUInteger longest = 0;
  for (size_t i = 0; i < sizeof(kRDLCollationLocales) / sizeof(*kRDLCollationLocales); i++) {
    NSString *name = @(kRDLCollationLocales[i][0]);
    NSUInteger length = [name length];
    // A name, or a name and a version or options after it: Latin1_General_100_CI_AS.
    if ([collation length] < length || length <= longest ||
        [[collation substringToIndex:length] caseInsensitiveCompare:name] != NSOrderedSame ||
        ([collation length] > length && [collation characterAtIndex:length] != '_'))
      continue;
    found = @(kRDLCollationLocales[i][1]);
    longest = length;
  }
  return found;
}

// How a dataset's text compares where its data is processed -- filters, sorts
// and groups -- as its CaseSensitivity, AccentSensitivity, WidthSensitivity and
// KanatypeSensitivity say: Auto is the data provider's say, and a document's is
// False, so text that differs only in those is the same. It is ordered in the
// locale the dataset's Collation names, or the report's Language.

@implementation RDLTextComparer {
  NSStringCompareOptions _options;
  NSCharacterSet *_foldedKana;
  NSLocale *_locale;
}

+ (instancetype)comparerInScope:(RDLEvalScope *)scope {
  RDLTextComparer *comparer = [[self alloc] init];
  RDLDataSet *dataSet = scope.dataSet;
  comparer->_options = (dataSet.caseSensitivity == RDLAutoBooleanTrue ? 0 : NSCaseInsensitiveSearch) |
                       (dataSet.accentSensitivity == RDLAutoBooleanTrue ? 0 : NSDiacriticInsensitiveSearch) |
                       (dataSet.widthSensitivity == RDLAutoBooleanTrue ? 0 : NSWidthInsensitiveSearch);
  if (dataSet.kanatypeSensitivity != RDLAutoBooleanTrue)
    comparer->_foldedKana =
        [NSCharacterSet characterSetWithRange:NSMakeRange(kRDLFirstFoldedKana, kRDLLastFoldedKana - kRDLFirstFoldedKana + 1)];
  NSString *identifier = RDLLocaleIdentifierOfCollation(dataSet.collation);
  comparer->_locale = identifier ? [NSLocale localeWithLocaleIdentifier:identifier] : RDLLocaleForLanguage(scope.language);
  // GNUstep's -compare:options:range:locale: collates by byte under the POSIX
  // (C) locale, so the case-, accent- and width-insensitive options are
  // ignored there and "apple" never equals "APPLE" -- which a filter or a sort
  // with no explicit collation would hit whenever the machine's locale is
  // POSIX (an unconfigured CI box). A nil locale uses Unicode's own folding,
  // which honours the options; a real collation locale keeps its ordering.
  if ([[comparer->_locale localeIdentifier] rangeOfString:@"POSIX"].location != NSNotFound)
    comparer->_locale = nil;
  return comparer;
}

// Hiragana as the katakana read the same, when kana type is not to count.
- (NSString *)folded:(NSString *)text {
  if (_foldedKana == nil || [text rangeOfCharacterFromSet:_foldedKana].location == NSNotFound)
    return text;
  NSUInteger length = [text length];
  unichar *characters = malloc(length * sizeof(unichar));
  [text getCharacters:characters range:NSMakeRange(0, length)];
  for (NSUInteger i = 0; i < length; i++)
    if (characters[i] >= kRDLFirstFoldedKana && characters[i] <= kRDLLastFoldedKana)
      characters[i] += kRDLHiraganaToKatakana;
  NSString *folded = [[NSString alloc] initWithCharacters:characters length:length];
  free(characters);
  return folded;
}

- (NSComparisonResult)compare:(NSString *)a to:(NSString *)b {
  NSString *left = [self folded:a ?: @""], *right = [self folded:b ?: @""];
  return [left compare:right options:_options range:NSMakeRange(0, [left length]) locale:_locale];
}

- (NSString *)keyOf:(NSString *)text {
  return [[self folded:text ?: @""] stringByFoldingWithOptions:_options locale:_locale];
}

- (BOOL)text:(NSString *)text contains:(NSString *)part {
  NSString *whole = [self folded:text ?: @""];
  return [whole rangeOfString:[self folded:part ?: @""] options:_options range:NSMakeRange(0, [whole length]) locale:_locale]
             .location != NSNotFound;
}

- (BOOL)ignoresCase {
  return (_options & NSCaseInsensitiveSearch) != 0;
}

@end
