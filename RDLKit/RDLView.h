#import <AppKit/AppKit.h>
@class RDLReport;
@class RDLLaidOutPage;
@class RDLDataBinder;

@interface RDLView : NSView
@property (nonatomic, strong) RDLReport *report;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *paramValues;
@property (nonatomic, assign) NSInteger pageIndex;
@property (nonatomic, copy) NSArray<RDLLaidOutPage *> *pages;
@property (nonatomic, strong) RDLDataBinder *documentBinder;
// What User!Language answers; nil is this machine's.
@property (nonatomic, copy) NSString *userLanguage;
- (void)applyPages:(NSArray<RDLLaidOutPage *> *)pages;
- (void)reloadLayout;
- (NSData *)PDFData;

// NSZeroRect past the last page; the gap between pages is in neither rect.
- (NSRect)rectOfPageAtIndex:(NSUInteger)index;
// The page above when `y` is in a gap; 0 when there are no pages.
- (NSUInteger)indexOfPageAtY:(CGFloat)y;

// `info` may be nil for the shared default; the paper is set to the report's page size either way.
- (NSPrintOperation *)printOperationWithPrintInfo:(NSPrintInfo *)info;
@end
