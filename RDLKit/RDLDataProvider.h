/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
#import "RDLReport.h"
#import "RDLJSONPath.h"

/* RDLKit's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif
@class RDLEvalScope;

// Where a dataset's rows come from -- documents, always. This kit is a local
// report viewer: the data is a file the host already has, content embedded in
// the report, or rows handed over in code. Shared data source references and
// database providers are deliberately not here; they belong to a report server,
// which is a different program.
//
// RDL says where in two places: the data
// source's DataProvider and ConnectString say what and where, and the dataset's
// Query/CommandText says which part of it to take -- a JSONPath, an XPath, or
// nothing at all for a flat file.
//
//   <DataSource Name="Films">
//     <ConnectionProperties>
//       <DataProvider>JSON</DataProvider>
//       <ConnectString>jsondoc=films.json</ConnectString>
//     </ConnectionProperties>
//   </DataSource>
//   <DataSet Name="Movies">
//     <Query><DataSourceName>Films</DataSourceName>
//            <CommandText>$.Movie[*]</CommandText></Query>
//   </DataSet>

typedef NS_ENUM(NSInteger, RDLDataProviderKind) {
  RDLDataProviderKindUnspecified = 0,
  RDLDataProviderKindJSON,
  RDLDataProviderKindXML,
  RDLDataProviderKindCSV,
};

RDLKIT_EXPORT RDLDataProviderKind RDLDataProviderKindFromString(NSString *name);
// "JSON" / "XML" / "CSV", as a DataProvider element is written.
RDLKIT_EXPORT NSString *RDLStringFromDataProviderKind(RDLDataProviderKind kind);

// A connection string, read into its parts: "jsondoc=films.json" is
// {"jsondoc": "films.json"}, and "data.csv;HasHeaders=true" is
// {"": "data.csv", "hasheaders": "true"} -- a bare first token is the document,
// which is how the CSV provider's strings are written. Keys are lower-cased,
// because RDL's own are written every which way.
//
// Quoting is .NET's DbConnectionStringBuilder's: a value that starts with " or
// ' runs to its closing quote, the quote doubled inside it, and may hold ";";
// "==" in a key is "="; any other value runs to the next ";" as written, quotes
// and all. RDLConnectionString quotes what needs it, in ' when the value holds
// a " and no ', otherwise in " with each " doubled.
RDLKIT_EXPORT NSDictionary<NSString *, NSString *> *RDLConnectionProperties(NSString *connectString);
// The inverse: the properties written back as a connect string. The document
// comes first and the options follow in a stable order, so editing a source in
// the designer does not rewrite the whole line every time.
RDLKIT_EXPORT NSString *RDLConnectionString(NSDictionary<NSString *, NSString *> *properties);
// Which key names the document for a kind of provider: a file to read
// ("jsondoc", "xmldoc", or the bare document for CSV), or content carried in
// the report ("jsondata", "xmldata", "data"). An editor asks for these rather
// than knowing the vocabulary.
RDLKIT_EXPORT NSString *RDLDocumentKeyForProviderKind(RDLDataProviderKind kind);
RDLKIT_EXPORT NSString *RDLInlineKeyForProviderKind(RDLDataProviderKind kind);

// Which of the two a data source reads. A connect string may hold both -- data
// kept in the report and a file beside it -- which is what makes a report
// testable: it carries a few representative rows for checking the layout, and
// a path to the real thing for when that is what is wanted. Without a say in
// which it reads, keeping both would be pointless, since the kept data would
// always win.
typedef NS_ENUM(NSInteger, RDLDocumentSource) {
  RDLDocumentSourceUnspecified = 0,
  // The data written into the report itself: "jsondata=[…]".
  RDLDocumentSourceEmbedded,
  // A document beside the report, or anywhere else it names.
  RDLDocumentSourceFile,
};
// "Use" in a connect string: `jsondata=[…];jsondoc=live.json;use=file`. A
// string that does not say reads whichever it has, the kept data first --
// which is what every connect string written before this meant.
RDLKIT_EXPORT NSString *const RDLConnectionUseKey;
RDLKIT_EXPORT RDLDocumentSource RDLDocumentSourceFromString(NSString *name);
RDLKIT_EXPORT NSString *RDLStringFromDocumentSource(RDLDocumentSource source);
// Which one these properties read, for a provider of that kind.
RDLKIT_EXPORT RDLDocumentSource RDLDocumentSourceOfProperties(
    NSDictionary<NSString *, NSString *> *properties, RDLDataProviderKind kind);
// The same properties saying they read that one, with what they hold of the
// other left where it is. Unspecified takes the say out again.
RDLKIT_EXPORT NSDictionary<NSString *, NSString *> *RDLPropertiesReading(
    NSDictionary<NSString *, NSString *> *properties, RDLDataProviderKind kind,
    RDLDocumentSource source);
// What a data source's connect string says, asked of the source rather than
// taken apart by each panel that shows one, and the connect string it would
// have saying something else. Nothing here changes the source: an editor
// sets the string it is given, so the change is undoable.
@interface RDLDataSource (RDLDocuments)
// Unspecified for a provider this kit does not read -- SQL, OLEDB -- which is
// kept as the file has it.
@property (nonatomic, readonly) RDLDataProviderKind providerKind;
// The file it names, and the data kept in the report; nil when it has none.
@property (nonatomic, readonly, copy) NSString *documentPath;
@property (nonatomic, readonly, copy) NSString *keptData;
// Which of the two it reads.
@property (nonatomic, readonly) RDLDocumentSource documentSource;
// A provider option as written, keys case ignored: "hasheaders", "delimiter".
- (NSString *)connectionOption:(NSString *)key;
// The same source naming `path` (nil or empty: none) and reading `source`; the
// data kept in the report and the options stay. nil when the provider is not
// one this kit reads.
- (NSString *)connectStringNamingDocument:(NSString *)path reading:(RDLDocumentSource)source;
// The document moved to `path`, read in place of any data kept: how a report
// is pointed at a file it was opened against.
- (NSString *)connectStringMovedToDocument:(NSString *)path;
// A connect string for `kind`, saying everything: the document or the data
// kept (nil or empty: none; the other is kept from this source), which it
// reads, and the options, which replace this source's.
- (NSString *)connectStringAs:(RDLDataProviderKind)kind
                     document:(NSString *)path
                     keptData:(NSString *)text
                      reading:(RDLDocumentSource)source
                      options:(NSDictionary<NSString *, NSString *> *)options;
@end

// A web document's URL with a dataset's QueryParameters added to its query
// string, after any it already has -- how SSRS's XML data extension hands query
// parameters to a web source.
RDLKIT_EXPORT NSURL *RDLURLAddingQueryItems(NSURL *url, NSArray<NSURLQueryItem *> *queryItems);

#pragma mark - Providers
//
// One protocol here, and one file per document format beside it:
// RDLJSONDataProvider, RDLXMLDataProvider, RDLCSVDataProvider. They are not
// imported from here -- they import this -- so include RDLKit.h, or the one
// you mean.

@protocol RDLDataProvider <NSObject>
// Matched against the data source's DataProvider, case-insensitively.
@property (nonatomic, readonly, copy) NSString *name;
// The rows of one dataset: an array of dictionaries, which is the shape
// RDLDataSet.rows takes everywhere else in the kit. nil (with `error` set) when
// the data could not be read; an empty array when it could and there are none.
//
// `documentData` is what the connect string pointed at, already loaded --
// providers do no I/O of their own, so a caller decides what may be opened.
// `query` is the dataset's CommandText as it was evaluated for this bind.
- (NSArray *)rowsFromData:(NSData *)documentData
                   query:(NSString *)query
                 dataSet:(RDLDataSet *)dataSet
              properties:(NSDictionary<NSString *, NSString *> *)properties
                   error:(NSError **)error;
@optional
// The document's columns in its own order, for a provider whose documents
// have one (a header row): the fields a dataset discovers come in that order.
- (NSArray<NSString *> *)columnsFromData:(NSData *)documentData
                              properties:(NSDictionary<NSString *, NSString *> *)properties;
@end

// The type a column holds, read off the values themselves. JSON says what its
// values are -- a number is a number and true is a boolean -- so a dataset read
// from one need not call everything a string. Text formats say nothing about
// type, and this does not guess for them: a column of "007" is not an integer
// just because it could be parsed as one.
//
// Mixed columns come back as String, and a column of nothing but nulls as
// Unknown, which is what "the report did not say" already means.
RDLKIT_EXPORT RDLFieldDataType RDLInferredFieldType(NSArray *rows, NSString *field);

#pragma mark - Binding

// Fills a report's datasets from what its data sources point at. One binder
// per bind: it holds where relative paths are resolved from and what it is
// allowed to open, so two of them may run at once with different answers.
@interface RDLDataBinder : NSObject
// Relative documents ("jsondoc=films.json") resolve against this -- the
// report's own file, normally. nil resolves against the working directory.
- (instancetype)initWithBaseURL:(NSURL *)baseURL;
@property (nonatomic, readonly, copy) NSURL *baseURL;
// The providers to match a data source against; the three built-in ones unless
// replaced. A host may add its own.
@property (nonatomic, copy) NSArray<id<RDLDataProvider>> *providers;
// NO by default, and deliberately: a report is a document that may arrive from
// anywhere, and "jsondoc=https://…" in one would otherwise fetch as soon as it
// was opened. A host that wants that says so.
@property (nonatomic, assign) BOOL allowsRemoteDocuments;
// What was skipped and why -- a data source naming a provider nobody
// implements, a document that could not be read. Binding a report is
// best-effort: one unreadable dataset should not stop the others.
@property (nonatomic, readonly, copy) NSArray<NSString *> *notes;

// Every dataset whose data source names a provider this binder has. Datasets
// bound another way (rows set in code, JSON in CommandText) are left alone.
// Returns NO only when nothing could be bound at all.
- (BOOL)bindReport:(RDLReport *)report error:(NSError **)error;
- (BOOL)bindDataSet:(RDLDataSet *)dataSet inReport:(RDLReport *)report error:(NSError **)error;
// Whether a dataset's data depends on the report's parameters: its source's
// ConnectString or its CommandText is an expression, or it has QueryParameters.
// RDLDataEvaluation binds such a dataset once the parameters have values, and
// -bindReport:error: leaves it alone.
- (BOOL)dataSetReadsParameters:(RDLDataSet *)dataSet inReport:(RDLReport *)report;
// The bytes at a location a report names -- an external image, say: a path or
// file URL, a relative one beside `baseURL`, or an http(s) URL when remote
// documents are allowed. nil, with `error` set, when it cannot be read.
- (NSData *)dataAtLocation:(NSString *)location error:(NSError **)error;
// A dataset bound with its ConnectString, CommandText and QueryParameters
// evaluated in `scope`, which holds the parameters worked out so far.
- (BOOL)bindDataSet:(RDLDataSet *)dataSet
           inReport:(RDLReport *)report
              scope:(RDLEvalScope *)scope
              error:(NSError **)error;
@end
