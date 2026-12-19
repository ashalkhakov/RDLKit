#import <AppKit/AppKit.h>

@class RDLDocument;

// Renders and exports the report; shares its document with the designer.
@interface RDLGeneratorWindow : NSWindowController
- (instancetype)initWithDocument:(RDLDocument *)document;
// Not `document`: shadowing NSWindowController's suppresses synthesis of the ivar.
@property (nonatomic, readonly, strong) RDLDocument *reportDocument;
- (void)openRdl:(id)sender;
- (void)bindData:(id)sender;
// Without the panels, so it can be tested; returns a one-line summary.
- (NSString *)readDataFetchingRemote:(BOOL)fetchRemote;
- (void)exportPDF:(id)sender;
- (void)exportHTML:(id)sender;
@end
