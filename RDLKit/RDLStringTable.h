/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
@class RDLReport;

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// Read as standard RDL: =Lookup("Title", Fields!Key.Value, Fields!Value.Value, "Strings").
RDLKIT_EXPORT NSString *const RDLStringTableDataSetName;
RDLKIT_EXPORT NSString *const RDLStringTableKeyField;
RDLKIT_EXPORT NSString *const RDLStringTableValueField;
RDLKIT_EXPORT NSString *const RDLStringTableDefaultName;

// Read from <language>.lproj/<Table>.strings; each key falls back on its own: fr-CA, fr, Base, the development language.
@interface RDLStringTable : NSObject
// Keyed by .lproj name (en, fr-CA, zh-Hans, Base); nil `developmentLanguage` is "en".
- (instancetype)initWithStringsByLocalization:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)stringsByLocalization
                          developmentLanguage:(NSString *)developmentLanguage;
// nil, with `error` set, when there is none or one cannot be read.
+ (instancetype)stringTableNamed:(NSString *)table
                     inDirectory:(NSURL *)directory
                           error:(NSError **)error;
// <Report>.strings beside the report, else Localizable.strings; nil (no error) when there is neither.
+ (instancetype)stringTableForReportAtURL:(NSURL *)reportURL;
// The bundle's development region is the last resort.
+ (instancetype)stringTableNamed:(NSString *)table
                        inBundle:(NSBundle *)bundle
                           error:(NSError **)error;

@property (nonatomic, readonly, copy) NSString *developmentLanguage;
@property (nonatomic, readonly, copy) NSArray<NSString *> *localizations;
// `language` as fr-CA or fr_CA; nil or empty is the development language.
- (NSDictionary<NSString *, NSString *> *)stringsForLanguage:(NSString *)language;
// nil when no localization has it.
- (NSString *)stringForKey:(NSString *)key language:(NSString *)language;
// Sorted by key.
- (NSArray<NSDictionary<NSString *, NSString *> *> *)rowsForLanguage:(NSString *)language;
// YES also when the report declares no such dataset; nil or empty `language` is this machine's.
- (BOOL)bindToReport:(RDLReport *)report language:(NSString *)language error:(NSError **)error;
@end
