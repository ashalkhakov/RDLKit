/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
@class RDLReport;

/* RDLKit's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// The dataset a report reads its localized text from, and its two fields: a
// report declares it and writes
//   =Lookup("Title", Fields!Key.Value, Fields!Value.Value, "Strings")
// which is standard RDL -- the same report runs on a report server given the
// dataset any other way.
RDLKIT_EXPORT NSString *const RDLStringTableDataSetName;
RDLKIT_EXPORT NSString *const RDLStringTableKeyField;
RDLKIT_EXPORT NSString *const RDLStringTableValueField;
// The table a report's own text is read from when it keeps it beside itself.
RDLKIT_EXPORT NSString *const RDLStringTableDefaultName;

// A report's localized text, as an app keeps its own: a table of strings per
// localization, read from <language>.lproj/<Table>.strings. It knows each
// localization's strings and decides which serve a reader: a key is looked up
// in the reader's language (fr-CA), then its parent (fr), then Base, then the
// development language -- each key on its own, so a translation that lacks a
// string falls back for that string alone.
//
// Given to a render as RDLRenderEnvironment's stringTable, it is bound, for
// the reader's language, to the dataset the report declares as
// RDLStringTableDataSetName (RDLDataEvaluation).
@interface RDLStringTable : NSObject
// `stringsByLocalization`: each localization's strings, key to text, keyed by
// its .lproj name (en, fr-CA, zh-Hans, Base). `developmentLanguage` is the
// last resort; nil is "en".
- (instancetype)initWithStringsByLocalization:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)stringsByLocalization
                          developmentLanguage:(NSString *)developmentLanguage;
// <localization>.lproj/<table>.strings for each localization in `directory`
// (a bundle's Resources, or any folder laid out the same). nil, with `error`
// set, when there is none, or one cannot be read.
+ (instancetype)stringTableNamed:(NSString *)table
                     inDirectory:(NSURL *)directory
                           error:(NSError **)error;
// The text kept beside a report: <language>.lproj/<Report>.strings in the
// report's folder, named as the report's file is (Invoice.rdl,
// Invoice.strings), else Localizable.strings there. nil when there is neither
// -- which is no error: most reports keep no text of their own.
+ (instancetype)stringTableForReportAtURL:(NSURL *)reportURL;
// The same from a bundle's resources; its development region is the last
// resort.
+ (instancetype)stringTableNamed:(NSString *)table
                        inBundle:(NSBundle *)bundle
                           error:(NSError **)error;

@property (nonatomic, readonly, copy) NSString *developmentLanguage;
@property (nonatomic, readonly, copy) NSArray<NSString *> *localizations;
// Every key, for a reader in `language` (a culture name: fr-CA or fr_CA; nil
// or empty is the development language), with the text that serves them.
- (NSDictionary<NSString *, NSString *> *)stringsForLanguage:(NSString *)language;
// One key's text for `language`; nil when no localization has it.
- (NSString *)stringForKey:(NSString *)key language:(NSString *)language;
// The rows of the dataset: one per key, RDLStringTableKeyField and
// RDLStringTableValueField, sorted by key.
- (NSArray<NSDictionary<NSString *, NSString *> *> *)rowsForLanguage:(NSString *)language;
// Those rows given to the dataset `report` declares as
// RDLStringTableDataSetName, for a reader in `language` (nil or empty: this
// machine's). YES when they were, or when the report declares no such
// dataset; NO, with `error`, when they could not be.
- (BOOL)bindToReport:(RDLReport *)report language:(NSString *)language error:(NSError **)error;
@end
