/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLReportDataSource.h"

@class RDLReport;
@class RDLReportViewController;
@class RDLView;
@protocol RDLBackend;

// All optional.
@protocol RDLReportViewerDelegate <NSObject>
@optional
// The viewer re-renders itself; this is for a host that keeps the values.
- (void)reportViewer:(RDLReportViewController *)viewer
    didChangeParameters:(NSDictionary<NSString *, id> *)parameters;
// notes: a line per unreadable data document or subreport; empty when none.
- (void)reportViewer:(RDLReportViewController *)viewer
    didRenderPageCount:(NSUInteger)pageCount
                 notes:(NSArray<NSString *> *)notes;
// NO stops it, for a host that exports via -dataUsingBackendNamed:. Unimplemented: a save panel asks where.
- (BOOL)reportViewer:(RDLReportViewController *)viewer
    shouldExportUsingBackend:(id<RDLBackend>)backend;
- (void)reportViewer:(RDLReportViewController *)viewer
    didExportData:(NSData *)data
     usingBackend:(id<RDLBackend>)backend
            toURL:(NSURL *)url;
// NO stops it; the host prints -printOperation itself.
- (BOOL)reportViewerShouldPrint:(RDLReportViewController *)viewer;
@end

// A report rendered page by page with a toolbar; embed its view, or use RDLReportViewerWindowController.
// dataSource is asked again on every render, including parameter changes; reports reading their own data need none.
@interface RDLReportViewController : NSViewController
- (instancetype)init;
- (instancetype)initWithReport:(RDLReport *)report;

@property (nonatomic, weak) id<RDLReportDataSource> dataSource;
@property (nonatomic, weak) id<RDLReportViewerDelegate> delegate;

@property (nonatomic, strong) RDLReport *report;
// baseURL: the folder relative names (data documents, subreports, images) resolve against.
- (void)loadReport:(RDLReport *)report baseURL:(NSURL *)baseURL;
- (BOOL)loadData:(NSData *)data baseURL:(NSURL *)baseURL error:(NSError **)error;
- (BOOL)loadURL:(NSURL *)url error:(NSError **)error;

// Text, or an array of text for multi-value parameters. Ungiven parameters take the report's default.
@property (nonatomic, copy) NSDictionary<NSString *, id> *parameterValues;
- (void)setValue:(id)value forParameter:(NSString *)name;
- (NSDictionary<NSString *, id> *)workedOutParameters;

- (void)reloadData;

@property (nonatomic, readonly) NSUInteger pageCount;
// Zero-based.
@property (nonatomic, assign) NSUInteger pageIndex;
// 1.0 is actual size.
@property (nonatomic, assign) CGFloat zoom;
@property (nonatomic, readonly, copy) NSArray<NSString *> *notes;
@property (nonatomic, assign) BOOL showsParameters;
@property (nonatomic, assign) BOOL showsToolbar;

// Names from +[RDLGenerator backends]: "PDF" and "HTML".
- (NSData *)dataUsingBackendNamed:(NSString *)name;
- (NSData *)dataUsingBackend:(id<RDLBackend>)backend;
- (BOOL)exportUsingBackendNamed:(NSString *)name toURL:(NSURL *)url error:(NSError **)error;
- (NSPrintOperation *)printOperation;

@property (nonatomic, readonly, strong) RDLView *reportView;

// Also answered through the responder chain for a host's menus and toolbar.
- (IBAction)goToFirstPage:(id)sender;
- (IBAction)goToPreviousPage:(id)sender;
- (IBAction)goToNextPage:(id)sender;
- (IBAction)goToLastPage:(id)sender;
- (IBAction)zoomIn:(id)sender;
- (IBAction)zoomOut:(id)sender;
- (IBAction)zoomToActualSize:(id)sender;
- (IBAction)refresh:(id)sender;
- (IBAction)toggleParameters:(id)sender;
- (IBAction)exportPDF:(id)sender;
- (IBAction)exportHTML:(id)sender;
- (IBAction)printReport:(id)sender;
- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item;
@end
