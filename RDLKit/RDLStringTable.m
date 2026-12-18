/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLStringTable.h"
#import "RDLDataProviderInternal.h"
#import "RDLExpression.h"
#import "RDLGenerator.h"
#import "RDLReport.h"

NSString *const RDLStringTableDataSetName = @"Strings";
NSString *const RDLStringTableKeyField = @"Key";
NSString *const RDLStringTableValueField = @"Value";
NSString *const RDLStringTableDefaultName = @"Localizable";

// What Xcode calls the localization every other one is drawn from.
static NSString *const kRDLBaseLocalization = @"Base";
static NSString *const kRDLDefaultDevelopmentLanguage = @"en";
static NSString *const kRDLLocalizationExtension = @"lproj";
static NSString *const kRDLStringsExtension = @"strings";

enum {
  RDLStringTableErrorNoLocalization = 40,
  RDLStringTableErrorUnreadable = 41,
};

// A culture name as an .lproj folder may spell it: fr_CA and fr-CA alike,
// case aside.
static NSString *RDLLocalizationKey(NSString *name) {
  return [[name stringByReplacingOccurrencesOfString:@"_" withString:@"-"] lowercaseString];
}

@implementation RDLStringTable {
  // Keyed by RDLLocalizationKey of the localization's name.
  NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *_strings;
  NSArray<NSString *> *_localizations;
  NSString *_developmentLanguage;
}

- (instancetype)initWithStringsByLocalization:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)stringsByLocalization
                          developmentLanguage:(NSString *)developmentLanguage {
  self = [super init];
  if (self) {
    NSMutableDictionary *strings = [NSMutableDictionary dictionary];
    for (NSString *name in stringsByLocalization)
      strings[RDLLocalizationKey(name)] = [stringsByLocalization[name] copy];
    _strings = [strings copy];
    _localizations = [[stringsByLocalization allKeys] sortedArrayUsingSelector:@selector(compare:)];
    _developmentLanguage = [developmentLanguage length] ? [developmentLanguage copy] : kRDLDefaultDevelopmentLanguage;
  }
  return self;
}

+ (instancetype)stringTableNamed:(NSString *)table
                     inDirectory:(NSURL *)directory
                           error:(NSError **)error {
  return [self stringTableNamed:table inDirectory:directory developmentLanguage:nil error:error];
}

+ (instancetype)stringTableForReportAtURL:(NSURL *)reportURL {
  NSString *report = [[reportURL lastPathComponent] stringByDeletingPathExtension];
  NSURL *folder = [reportURL URLByDeletingLastPathComponent];
  if (folder == nil)
    return nil;
  RDLStringTable *own = [report length] ? [self stringTableNamed:report inDirectory:folder error:NULL] : nil;
  return own ?: [self stringTableNamed:RDLStringTableDefaultName inDirectory:folder error:NULL];
}

+ (instancetype)stringTableNamed:(NSString *)table
                        inBundle:(NSBundle *)bundle
                           error:(NSError **)error {
  NSURL *resources = [bundle resourceURL] ?: [bundle bundleURL];
  return [self stringTableNamed:table
                    inDirectory:resources
            developmentLanguage:[bundle developmentLocalization]
                          error:error];
}

+ (instancetype)stringTableNamed:(NSString *)table
                     inDirectory:(NSURL *)directory
             developmentLanguage:(NSString *)developmentLanguage
                           error:(NSError **)error {
  NSFileManager *files = [NSFileManager defaultManager];
  NSArray<NSString *> *entries = [files contentsOfDirectoryAtPath:[directory path] error:NULL];
  NSString *fileName = [table stringByAppendingPathExtension:kRDLStringsExtension];
  NSMutableDictionary *byLocalization = [NSMutableDictionary dictionary];
  for (NSString *entry in entries) {
    if ([[entry pathExtension] caseInsensitiveCompare:kRDLLocalizationExtension] != NSOrderedSame)
      continue;
    NSString *path = [[[directory path] stringByAppendingPathComponent:entry]
        stringByAppendingPathComponent:fileName];
    if (![files fileExistsAtPath:path])
      continue;
    NSDictionary *strings = [self stringsFileAtPath:path];
    if (strings == nil) {
      if (error)
        *error = RDLDataError(RDLStringTableErrorUnreadable,
                              [NSString stringWithFormat:@"%@/%@ is not a strings file this can read",
                                                         entry, fileName]);
      return nil;
    }
    byLocalization[[entry stringByDeletingPathExtension]] = strings;
  }
  if ([byLocalization count] == 0) {
    if (error)
      *error = RDLDataError(RDLStringTableErrorNoLocalization,
                            [NSString stringWithFormat:@"no <language>.lproj/%@ in %@",
                                                       fileName, [directory path]]);
    return nil;
  }
  return [[self alloc] initWithStringsByLocalization:byLocalization developmentLanguage:developmentLanguage];
}

// A .strings file, UTF-8 or UTF-16 as Xcode writes them: "key" = "text";
// The encoding is decided here, not guessed: UTF-16 says so with its byte
// order mark, and anything else is UTF-8. Asking NSString to guess reads a
// UTF-8 file without a mark in the machine's code page on Windows, which
// turns "à" into "Ã ".
+ (NSDictionary<NSString *, NSString *> *)stringsFileAtPath:(NSString *)path {
  NSData *bytes = [NSData dataWithContentsOfFile:path];
  if (bytes == nil)
    return nil;
  const unsigned char *b = [bytes bytes];
  BOOL utf16 = [bytes length] >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF));
  NSString *text = [[NSString alloc] initWithData:bytes
                                         encoding:utf16 ? NSUnicodeStringEncoding : NSUTF8StringEncoding];
  if (text == nil)
    return nil;
  // A UTF-8 file may start with a mark too, which is not part of the first key.
  if ([text hasPrefix:@"\uFEFF"])
    text = [text substringFromIndex:1];
  @try {
    id strings = [text propertyListFromStringsFileFormat];
    return [strings isKindOfClass:[NSDictionary class]] ? strings : nil;
  } @catch (NSException *e) {
    return nil;
  }
}

- (NSString *)developmentLanguage {
  return _developmentLanguage;
}

- (NSArray<NSString *> *)localizations {
  return _localizations;
}

// The localizations that serve a reader, the most particular first: fr-CA,
// fr, Base, the development language.
- (NSArray<NSString *> *)fallbackChainForLanguage:(NSString *)language {
  NSMutableArray *chain = [NSMutableArray array];
  NSString *key = [language length] ? RDLLocalizationKey(language) : nil;
  while ([key length]) {
    [chain addObject:key];
    NSRange dash = [key rangeOfString:@"-" options:NSBackwardsSearch];
    key = dash.location == NSNotFound ? nil : [key substringToIndex:dash.location];
  }
  for (NSString *last in @[ kRDLBaseLocalization, _developmentLanguage ]) {
    NSString *k = RDLLocalizationKey(last);
    if (![chain containsObject:k])
      [chain addObject:k];
  }
  return chain;
}

- (NSDictionary<NSString *, NSString *> *)stringsForLanguage:(NSString *)language {
  NSMutableDictionary *strings = [NSMutableDictionary dictionary];
  // The least particular first, each overlaid by the more particular.
  for (NSString *localization in [[self fallbackChainForLanguage:language] reverseObjectEnumerator]) {
    NSDictionary *these = _strings[localization];
    if (these)
      [strings addEntriesFromDictionary:these];
  }
  return [strings copy];
}

- (NSString *)stringForKey:(NSString *)key language:(NSString *)language {
  for (NSString *localization in [self fallbackChainForLanguage:language]) {
    NSString *text = _strings[localization][key];
    if (text)
      return text;
  }
  return nil;
}

- (NSArray<NSDictionary<NSString *, NSString *> *> *)rowsForLanguage:(NSString *)language {
  NSDictionary *strings = [self stringsForLanguage:language];
  NSMutableArray *rows = [NSMutableArray arrayWithCapacity:[strings count]];
  for (NSString *key in [[strings allKeys] sortedArrayUsingSelector:@selector(compare:)])
    [rows addObject:@{RDLStringTableKeyField : key, RDLStringTableValueField : strings[key]}];
  return rows;
}

- (BOOL)bindToReport:(RDLReport *)report language:(NSString *)language error:(NSError **)error {
  if ([report dataSetNamed:RDLStringTableDataSetName] == nil)
    return YES;
  NSString *reader = [language length] ? language : RDLHostLanguage();
  return [RDLGenerator bindRows:[self rowsForLanguage:reader]
                      toDataSet:RDLStringTableDataSetName
                       inReport:report
                          error:error];
}

@end
