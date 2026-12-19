// One open report as an NSDocument: file identity, save state and undo stack. Mutations go through RDLEditor.
#import <AppKit/AppKit.h>
#import "RDLChange.h"
#import "RDLReportDataSource.h"

@class RDLReport;
@class RDLEditingContext;

@class RDLParameterValues;
@class RDLDataBinder;
@class RDLRenderEnvironment;
@class RDLStringTable;

@interface RDLDocument : NSDocument
// Replacing it wholesale (open, revert) is a load: it clears undo and dirty.
@property (nonatomic, readonly, strong) RDLReport *report;
// Weak: the context holds the document; the window controller keeps the context alive.
@property (nonatomic, weak) RDLEditingContext *context;
// NSDocument's change count.
@property (nonatomic, assign, getter=isDirty) BOOL dirty;
// Preview and export bindings; editing them does not dirty the document.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *paramValues;
// Multi-value parameters; a parameter is in this or paramValues, never both.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSArray<NSString *> *> *multiParamValues;
// Text for single-value parameters, arrays of text for multi-value ones.
- (NSDictionary<NSString *, id> *)suppliedParameters;

- (instancetype)initWithReport:(RDLReport *)report;
// undoManager: the host's, shared with its other editors; nil makes one.
- (instancetype)initWithReport:(RDLReport *)report undoManager:(NSUndoManager *)undoManager;

// Asked per dataset on each read; a dataset it answers nil for is read as the report says.
@property (nonatomic, weak) id<RDLReportDataSource> dataSource;
- (NSDictionary<NSString *, id> *)workedOutParameters;

// Where a report opened untitled (e.g. a bundled sample) came from; relative names resolve against it when there is no fileURL.
@property (nonatomic, copy) NSURL *originURL;
// nil when neither fileURL nor originURL is set.
- (NSURL *)baseURL;

- (void)loadReport:(RDLReport *)report;
- (void)loadReport:(RDLReport *)report originURL:(NSURL *)originURL;
// Swaps the report as an edit, keeping undo and the file: used when re-parsing edited source.
- (void)takeReport:(RDLReport *)report;
- (BOOL)openURL:(NSURL *)url error:(NSError **)error;
- (BOOL)saveToURL:(NSURL *)url error:(NSError **)error;
// NO with an error when there is no file yet.
- (BOOL)saveWithError:(NSError **)error;

- (void)syncParamValuesFromReport;
- (void)setParamValue:(NSString *)value forName:(NSString *)name;
- (void)setParamValues:(NSArray<NSString *> *)values forName:(NSString *)name;
// Reverts the parameter to the report's own default.
- (void)clearParamValueForName:(NSString *)name;
- (void)clearGivenParameterValues;
- (RDLParameterValues *)parameterValues;
- (RDLDataBinder *)dataBinder;

// What User!Language answers and the stringTable language; nil means this machine's. Does not dirty the document.
@property (nonatomic, copy) NSString *previewLanguage;
// Bound to the dataset the report declares as Strings. Unset, the table beside the report's file, or nil.
@property (nonatomic, strong) RDLStringTable *stringTable;
- (RDLRenderEnvironment *)renderEnvironment;

// Set by the last read, so re-renders fetch remotely only on terms the reader already agreed to.
@property (nonatomic, assign) BOOL fetchesRemoteDocuments;

// Binds every data source; one failing doesn't stop the others. NO only when nothing was bound.
// Relative documents resolve against the report's file; http(s) is fetched only when fetchRemote is YES.
- (BOOL)bindDataSourcesFetchingRemote:(BOOL)fetchRemote
                                notes:(NSArray<NSString *> **)notes
                                error:(NSError **)error;
// Resolves subreports beside this document's file, as MS-RDL does. Returns a line per failure. Idempotent.
- (NSArray<NSString *> *)loadSubreports;
- (void)setDocumentPath:(NSString *)path forDataSourceNamed:(NSString *)name;
- (NSArray<RDLDataSource *> *)unreadableDataSources;
// A name when the document is beside the report, so they move together; otherwise the full path.
- (NSString *)pathNamingDocument:(NSString *)path;
@property (nonatomic, readonly, copy) NSString *renderInputsSummary;

// --- Export ---------------------------------------------------------------
- (NSArray<id<RDLBackend>> *)exportBackends;
- (id<RDLBackend>)exportBackendForPathExtension:(NSString *)pathExtension;
- (NSString *)suggestedFileNameForBackend:(id<RDLBackend>)backend;
- (NSData *)exportDataUsingBackend:(id<RDLBackend>)backend;
- (BOOL)exportUsingBackend:(id<RDLBackend>)backend
                     toURL:(NSURL *)url
                     error:(NSError **)error;

- (NSString *)XMLString;

// Marks the document dirty and posts the change. Views should not call it.
- (void)noteChange:(RDLChange *)change;
// Posts without dirtying, for changes that are not document edits.
- (void)postChange:(RDLChange *)change;
@end
