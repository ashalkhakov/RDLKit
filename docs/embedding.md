# Using RDLKit in an application

RDLKit is two libraries an application links: `RDLKit`, the generator, and `RDLKitUI`, the viewer and the designer as components. `Examples/ReportHost` is the smallest application using both.

## The libraries

Every release publishes the libraries with what an application compiles
against, as gnustep-release-actions' `scripts/deps.sh` fetches them for a
repository whose `.github/pins.env` says `RDLKIT_VERSION=<version>`:

| Platform | Archive | What is in it | Compile and link |
| --- | --- | --- | --- |
| macOS | `rdlkit-<version>-apple.zip`, unpacked into `.deps/` | `RDLKit.xcframework`, `RDLKitUI.xcframework` (arm64 and x86_64), and `bin/rdlgen` (universal; finds `RDLKit.framework` in the zip beside it) | add them to the Xcode project, or `-F .deps/RDLKit.xcframework/macos-arm64_x86_64 -F .deps/RDLKitUI.xcframework/macos-arm64_x86_64 -framework RDLKitUI -framework RDLKit`; embed both |
| GNUstep | `rdlkit-<version>-ubuntu22.04-<arch>.tar.xz` (x86_64, aarch64), unpacked at `/` | `libRDLKit`, `libRDLKitUI`, their headers in `Library/Headers/RDLKit` and `…/RDLKitUI`, `RDLKitUI`'s XIBs in `Library/Libraries/RDLKitUI/Versions/0/Resources`, and `rdlgen`, `RDLDesigner` | `-lRDLKitUI -lRDLKit` (gnustep-make: `xxx_GUI_LIBS += -lRDLKitUI -lRDLKit`; the headers are on GNUstep's header path) |

On both, `#import <RDLKit/RDLKit.h>` and `#import <RDLKitUI/RDLKitUI.h>`.
`make -f Makefile.apple installcheck` and `make check` on GNUstep compile
`Scripts/installcheck/rdlkit-check.m` and `Examples/ReportHost` against what
`make install` installed, and run them (`Scripts/installcheck.sh`).

## Generator API

```
// The documents the report itself names -- see data.md, Data sources.
[[[RDLDataBinder alloc] initWithBaseURL:folder] bindReport:report error:&err];
// Or rows the host has in hand:
[RDLGenerator bindJSONString:json toDataSet:@"Items" inReport:report error:&err];
NSArray *pages = [RDLGenerator pagesForReport:report parameters:@{ @"InvoiceNo": @"A-1042" }];
NSData *pdf = [RDLGenerator PDFForReport:report parameters:params];
NSString *html = [RDLGenerator HTMLStringForReport:report parameters:params];
id<RDLBackend> b = [RDLGenerator backendNamed:@"HTML"];
NSData *out = [RDLGenerator renderPages:pages title:report.name usingBackend:b];
// A label printer: see rdl-support.md, Label printers.
RDLZPLBackend *zpl = [[RDLZPLBackend alloc] init];
zpl.dotsPerInch = 300;
zpl.printerFonts = @{ @"Arial" : @"E:ARIAL.TTF" };
NSData *label = [RDLGenerator renderReport:report parameters:params usingBackend:zpl];
```

## Embedding the viewer and the designer

`RDLKitUI` is the viewer and the designer as components: AppKit view
controllers, the same code on macOS and GNUstep, that assume nothing about the
application they are in -- not its delegate, its menu bar, its document
controller or one report per window. Several can be open in one window.
`Examples/ReportHost/ReportHost.m` embeds both.

### Rows from the host

Both ask a data source for each dataset's rows before every render -- the
first, a Refresh, and each time a parameter's value changes -- with the
parameters as that render works them out. A dataset it answers `nil` for is
read as the report says.

```objc
@interface StockHost : NSObject <RDLReportDataSource>
@end
@implementation StockHost
- (id)rowsForDataSet:(NSString *)dataSetName
            inReport:(RDLReport *)report
          parameters:(NSDictionary<NSString *, id> *)parameters {
  if (![dataSetName isEqualToString:@"Items"])
    return nil;                      // the report reads it itself
  // An array of dictionaries (or any key-value-coding objects), keyed by the
  // fields' DataField names -- or a JSON string holding one.
  return [self.store itemsInRegion:parameters[@"Region"]];
}
@end
```

`+[RDLGenerator bindRows:toDataSet:inReport:error:]` and
`bindJSONString:toDataSet:inReport:error:` do the same for a report rendered
without a viewer.

### The viewer

```objc
RDLReportViewController *viewer = [[RDLReportViewController alloc] init];
viewer.dataSource = host;            // rows, asked again on every parameter change
viewer.delegate = host;              // optional: parameters changed, rendered, export and print hooks
[viewer loadURL:reportURL error:&error];         // or -loadData:baseURL:error:, or .report = ...
viewer.parameterValues = @{ @"Region" : @"North" };
[[viewer view] setFrame:[container bounds]];
[container addSubview:[viewer view]];

// Or a window of its own:
RDLReportViewerWindowController *wc = [[RDLReportViewerWindowController alloc] initWithViewer:viewer];
[wc showWindow:nil];
```

Its bar walks the pages, zooms, shows the report's parameters (the same
prompts as the designer's preview, with their valid values and defaults),
refreshes, exports PDF and HTML and prints. A host with its own toolbar hides
the bar (`showsToolbar = NO`) and sends `goToNextPage:`, `zoomIn:`,
`refresh:`, `exportPDF:`, `printReport:` and the rest to the first responder:
the viewer answers them from inside its view, and validates them. Export and
print go through the delegate first (`reportViewer:shouldExportUsingBackend:`,
`reportViewerShouldPrint:`), so a host can take them over; it can also render
directly: `-dataUsingBackendNamed:@"PDF"`, `-exportUsingBackendNamed:toURL:error:`,
`-printOperation`.

### The designer

```objc
RDLReportDesigner *designer = [[RDLReportDesigner alloc] initWithReport:nil
                                                            undoManager:hostUndo]; // or -init
designer.delegate = host;            // changed, dirty, open a subreport
designer.dataSource = host;          // rows for its preview and export
[designer loadData:fileData baseURL:fileURL error:&error];   // the host owns the file
[[designer view] setFrame:[editorArea bounds]];
[editorArea addSubview:[designer view]];

// Saving is the host's:
[[designer RDLData] writeToURL:fileURL options:NSDataWritingAtomic error:&error];
[designer markSaved];
```

Its view is the whole designer in a split: the outline, datasets, insert
palette and problems; the canvas (with its Source and dataset editors) and the
row and column groups under it; the report, attributes and style inspectors.
A host with sidebars of its own takes the parts instead:

```objc
designer.embedsSidePanes = NO;       // view is now the editor alone
designer.embedsGroupsPane = NO;      // and the groups pane is the host's too
[leftSidebar addSubview:designer.navigatorPane];
[rightSidebar addSubview:designer.inspectorPane];
[bottomPanel addSubview:designer.groupsPane];
```

A host that spreads the designer over a window of its own, as an IDE spreads
an editor's parts over its panes (UDCode's RDL extension), makes it *hosted*:

```objc
designer.hosted = YES;               // before its view is shown; once
[outlineArea addSubview:designer.navigatorPane];  // Outline and Datasets alone
for (NSViewController *inspector in designer.inspectorControllers)
  [self addInspectorTab:inspector];  // Report, Attributes, Style
[self setLibrary:designer.insertController];      // the insert palette
[self addBottomPane:designer.groupsController];   // the row and column groups
```

Hosted, the side panes and the groups pane are the host's, the problems are
the host's to list (`+[RDLChecker checkReport:]`), and the editor has no
Preview/Source switch, since the host has the text. The delegate's
`reportDesigner:showPart:` asks the host to bring a part forward: the
Attributes inspector when something is selected, the groups for Row and
Column Groups.

The delegate hears `reportDesignerDidChange:` on every edit, undo and redo,
and `reportDesigner:didChangeDirty:` when the dirty state flips;
`reportDesigner:openSubreportAtURL:` lets the host open a subreport the way it
opens files. The window it sits in gives it its undo and the field editor its
expression fields complete with:

```objc
- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)window {
  return [self.focusedDesigner undoManager];
}
- (id)windowWillReturnFieldEditor:(NSWindow *)window toObject:(id)client {
  return [self.focusedDesigner fieldEditorForClient:client];  // nil for fields not its own
}
```

Commands travel the responder chain and are validated there
(`-validateUserInterfaceItem:`): the designer installs no menu items.
`+[RDLReportDesigner commands]` lists them -- title, action, key equivalent,
and the menu (Edit, Arrange, View, Report) RDLDesigner puts them in -- for a
host to build its menus or toolbar with a nil target; `-performCommand:` sends
one as such an item would, and `-selectItemNamed:` takes the designer to an
item. `RDLReportDesignerWindowController` is the designer in a window of its
own, which is what RDLDesigner's documents open.
