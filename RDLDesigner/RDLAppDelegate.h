#import <AppKit/AppKit.h>
@class RDLReport;
@class RDLWelcomeWindow;
@class RDLGeneratorWindow;
@class RDLEditingContext;

@class RDLDocument;

@interface RDLAppDelegate : NSObject <NSApplicationDelegate>
@property (nonatomic, strong) RDLWelcomeWindow *welcome;
@property (nonatomic, strong) RDLGeneratorWindow *generator;
// nil when no report is open.
- (RDLDocument *)currentDocument;
- (RDLEditingContext *)currentContext;
- (RDLDocument *)openDocumentWithReport:(RDLReport *)report;
// For a sample: unsaved, but its relative names resolve beside originURL.
- (RDLDocument *)openDocumentWithReport:(RDLReport *)report originURL:(NSURL *)originURL;
@property (nonatomic, strong) IBOutlet NSMenu *mainMenu;
@property (nonatomic, strong) IBOutlet NSMenu *samplesMenu;
- (void)openSample:(NSMenuItem *)sender;
- (void)toggleGrid:(id)sender;
- (BOOL)validateMenuItem:(NSMenuItem *)item;
- (void)showDesigner:(id)sender;
- (void)showGenerator:(id)sender;
- (void)showLibrary:(id)sender;
@end
