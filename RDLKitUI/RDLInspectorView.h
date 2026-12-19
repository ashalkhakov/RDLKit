#import <AppKit/AppKit.h>

@class RDLEditingContext;

// Which right-pane tab an inspector serves, as Xcode splits its inspectors.
typedef NS_ENUM(NSInteger, RDLInspectorShows) {
  RDLInspectorShowsAttributes = 0,
  RDLInspectorShowsReport,
  RDLInspectorShowsStyle,
};

@interface RDLInspectorView : NSView
// Set after -initWithCoder: (the view comes from RDLReportDesigner.xib); setting it builds and fills the sections.
@property (nonatomic, strong) RDLEditingContext *context;
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
@property (nonatomic, assign) RDLInspectorShows shows;
- (void)reload;
// Reads a finished control back into the model.
- (void)changed:(id)sender;
// Embeds the file and shows it in the selected image, as one step. NO with error when it can't be embedded.
- (BOOL)importImageFromURL:(NSURL *)url error:(NSError **)error;
@end
