/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
#import "RDLReport.h"

@class RDLDataBinder;
@class RDLRenderEnvironment;

// Loads the definitions a report's Subreports name. MS-RDL: a relative name resolves in the folder of the report that names it.
// An unloaded subreport still renders, as MS-RDL's "Error: Subreport could not be shown" text box.
@interface RDLSubreportLoader : NSObject
// Usually the parent report's own file; nil resolves against the working directory.
- (instancetype)initWithBaseURL:(NSURL *)baseURL;
@property (nonatomic, readonly, copy) NSURL *baseURL;
// Defaults to one rooted at the same folder; a host that allows remote documents supplies its own.
@property (nonatomic, strong) RDLDataBinder *binder;
// A definition declaring a Strings dataset gets the text beside its own file, else the environment's stringTable.
@property (nonatomic, strong) RDLRenderEnvironment *environment;
// Self-reference is stopped by identity at any depth; this limits honest chains that are too long.
@property (nonatomic, assign) NSUInteger maximumDepth; // default 5
// Best effort: a missing subreport does not stop the rest.
@property (nonatomic, readonly, copy) NSArray<NSString *> *notes;

// Includes subreports in rectangles and tablix cells, recursively. NO only when nothing that needed loading could be.
- (BOOL)loadSubreportsInReport:(RDLReport *)report error:(NSError **)error;
// Cached, so a subreport in a detail row is read once.
- (RDLReport *)reportNamed:(NSString *)reportName error:(NSError **)error;
// Names omit the .rdl extension; MS-RDL's absolute form ("/detail/Crates") resolves against the base URL, not the file system root.
- (NSURL *)URLForReportName:(NSString *)reportName;
@end
