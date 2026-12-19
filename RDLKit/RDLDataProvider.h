/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
#import "RDLReport.h"
#import "RDLJSONPath.h"

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif
@class RDLEvalScope;

// Data always comes from documents: a local viewer has no shared data sources or database providers.
// The data source's DataProvider and ConnectString say what and where; the dataset's CommandText says which part (JSONPath, XPath, or nothing).

typedef NS_ENUM(NSInteger, RDLDataProviderKind) {
  RDLDataProviderKindUnspecified = 0,
  RDLDataProviderKindJSON,
  RDLDataProviderKindXML,
  RDLDataProviderKindCSV,
};

RDLKIT_EXPORT RDLDataProviderKind RDLDataProviderKindFromString(NSString *name);
RDLKIT_EXPORT NSString *RDLStringFromDataProviderKind(RDLDataProviderKind kind);

// "data.csv;HasHeaders=true" is {"": "data.csv", "hasheaders": "true"}; keys are lower-cased because RDL files vary.
// Quoting follows .NET's DbConnectionStringBuilder.
RDLKIT_EXPORT NSDictionary<NSString *, NSString *> *RDLConnectionProperties(NSString *connectString);
// Options in a stable order, so editing in the designer does not rewrite the whole line.
RDLKIT_EXPORT NSString *RDLConnectionString(NSDictionary<NSString *, NSString *> *properties);
// "jsondoc", "xmldoc", or the bare document for CSV; "jsondata", "xmldata", "data" for embedded content.
RDLKIT_EXPORT NSString *RDLDocumentKeyForProviderKind(RDLDataProviderKind kind);
RDLKIT_EXPORT NSString *RDLInlineKeyForProviderKind(RDLDataProviderKind kind);

// A connect string may hold both, so a report can carry sample rows and still point at the real file.
typedef NS_ENUM(NSInteger, RDLDocumentSource) {
  RDLDocumentSourceUnspecified = 0,
  // "jsondata=[…]"
  RDLDocumentSourceEmbedded,
  RDLDocumentSourceFile,
};
// `jsondata=[…];jsondoc=live.json;use=file`. Without it, whichever is there is read, embedded data first.
RDLKIT_EXPORT NSString *const RDLConnectionUseKey;
RDLKIT_EXPORT RDLDocumentSource RDLDocumentSourceFromString(NSString *name);
RDLKIT_EXPORT NSString *RDLStringFromDocumentSource(RDLDocumentSource source);
RDLKIT_EXPORT RDLDocumentSource RDLDocumentSourceOfProperties(
    NSDictionary<NSString *, NSString *> *properties, RDLDataProviderKind kind);
// Unspecified removes the key; what the properties hold of the other is kept.
RDLKIT_EXPORT NSDictionary<NSString *, NSString *> *RDLPropertiesReading(
    NSDictionary<NSString *, NSString *> *properties, RDLDataProviderKind kind,
    RDLDocumentSource source);
// Nothing here changes the source: an editor sets the string, so the change is undoable.
@interface RDLDataSource (RDLDocuments)
// Unspecified for a provider this kit does not read (SQL, OLEDB), kept as the file has it.
@property (nonatomic, readonly) RDLDataProviderKind providerKind;
// nil when it has none.
@property (nonatomic, readonly, copy) NSString *documentPath;
@property (nonatomic, readonly, copy) NSString *keptData;
@property (nonatomic, readonly) RDLDocumentSource documentSource;
// Keys case-insensitive: "hasheaders", "delimiter".
- (NSString *)connectionOption:(NSString *)key;
// `path` nil or empty means none; embedded data and options stay. nil when the provider is not one this kit reads.
- (NSString *)connectStringNamingDocument:(NSString *)path reading:(RDLDocumentSource)source;
// Read in place of any embedded data.
- (NSString *)connectStringMovedToDocument:(NSString *)path;
// nil or empty document means none, the other kept from this source; the options replace this source's.
- (NSString *)connectStringAs:(RDLDataProviderKind)kind
                     document:(NSString *)path
                     keptData:(NSString *)text
                      reading:(RDLDocumentSource)source
                      options:(NSDictionary<NSString *, NSString *> *)options;
@end

// After any it already has, as SSRS's XML data extension does.
RDLKIT_EXPORT NSURL *RDLURLAddingQueryItems(NSURL *url, NSArray<NSURLQueryItem *> *queryItems);

#pragma mark - Providers
// Implementations import this, not the reverse; include RDLKit.h or the one you mean.

@protocol RDLDataProvider <NSObject>
// Matched case-insensitively against the data source's DataProvider.
@property (nonatomic, readonly, copy) NSString *name;
// An array of dictionaries; nil with `error` when unreadable, empty when there are none.
// Providers do no I/O: `documentData` is already loaded, and `query` is the evaluated CommandText.
- (NSArray *)rowsFromData:(NSData *)documentData
                   query:(NSString *)query
                 dataSet:(RDLDataSet *)dataSet
              properties:(NSDictionary<NSString *, NSString *> *)properties
                   error:(NSError **)error;
@optional
// For a provider whose documents have a column order (a header row).
- (NSArray<NSString *> *)columnsFromData:(NSData *)documentData
                              properties:(NSDictionary<NSString *, NSString *> *)properties;
@end

// Only from typed values (JSON); text formats are not guessed ("007" is not an integer). Mixed is String, all-null Unknown.
RDLKIT_EXPORT RDLFieldDataType RDLInferredFieldType(NSArray *rows, NSString *field);

#pragma mark - Binding

// One binder per bind, so two may run at once with different base URLs and permissions.
@interface RDLDataBinder : NSObject
// Usually the report's own file; nil resolves against the working directory.
- (instancetype)initWithBaseURL:(NSURL *)baseURL;
@property (nonatomic, readonly, copy) NSURL *baseURL;
// The three built-in ones unless replaced.
@property (nonatomic, copy) NSArray<id<RDLDataProvider>> *providers;
// NO by default: a report may arrive from anywhere, and would otherwise fetch remote documents as soon as it is opened.
@property (nonatomic, assign) BOOL allowsRemoteDocuments;
// Best effort: one unreadable dataset does not stop the others.
@property (nonatomic, readonly, copy) NSArray<NSString *> *notes;

// Datasets bound another way are left alone. NO only when nothing could be bound at all.
- (BOOL)bindReport:(RDLReport *)report error:(NSError **)error;
- (BOOL)bindDataSet:(RDLDataSet *)dataSet inReport:(RDLReport *)report error:(NSError **)error;
// Such a dataset is bound by RDLDataEvaluation once parameters have values; -bindReport:error: leaves it alone.
- (BOOL)dataSetReadsParameters:(RDLDataSet *)dataSet inReport:(RDLReport *)report;
// A path, file URL, one relative to `baseURL`, or http(s) when remote documents are allowed. nil with `error` when unreadable.
- (NSData *)dataAtLocation:(NSString *)location error:(NSError **)error;
// `scope` holds the parameters worked out so far.
- (BOOL)bindDataSet:(RDLDataSet *)dataSet
           inReport:(RDLReport *)report
              scope:(RDLEvalScope *)scope
              error:(NSError **)error;
@end
