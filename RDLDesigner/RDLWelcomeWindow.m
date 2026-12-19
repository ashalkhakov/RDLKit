#import "RDLWelcomeWindow.h"

NSString * const RDLOpenDesignerNotification = @"RDLOpenDesignerNotification";
NSString * const RDLOpenGeneratorNotification = @"RDLOpenGeneratorNotification";

// Card labels pass clicks through to the button beneath (an unselectable field
// still answers -hitTest:); ibtool drops subviews of an NSButton, so they can't nest.
@interface RDLCardLabel : NSTextField
@end

@implementation RDLCardLabel
- (NSView *)hitTest:(NSPoint)point {
  (void)point;
  return nil;
}
@end

@interface RDLWelcomeWindow ()
@property (nonatomic, strong) IBOutlet NSButton *designerCard, *generatorCard;
@end

@implementation RDLWelcomeWindow

- (instancetype)init {
  return [super initWithWindowNibName:@"RDLWelcomeWindow"];
}

// GNUstep shows "Button" otherwise, and a XIB can't hold an empty title (IB drops title="").
- (void)windowDidLoad {
  [super windowDidLoad];
  [_designerCard setTitle:@""];
  [_generatorCard setTitle:@""];
}

- (void)openGenerator:(id)sender {
  (void)sender;
  [[NSNotificationCenter defaultCenter] postNotificationName:RDLOpenGeneratorNotification object:self];
}

- (void)openDesigner:(id)sender {
  (void)sender;
  [[NSNotificationCenter defaultCenter] postNotificationName:RDLOpenDesignerNotification object:self];
}

@end
