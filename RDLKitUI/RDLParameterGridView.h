/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLParameterLayout, RDLParameterGridView;

@protocol RDLParameterGridViewDelegate <NSObject>
- (void)parameterGridDidChangeSelection:(RDLParameterGridView *)grid;
- (void)parameterGrid:(RDLParameterGridView *)grid
    moveParameterNamed:(NSString *)name
              toColumn:(NSUInteger)column
                   row:(NSUInteger)row;
- (void)parameterGridDidDoubleClick:(RDLParameterGridView *)grid;
@end

// Draws a parameter layout's cells; a click picks one, a drag moves its parameter to another, the menu acts on the one under it.
@interface RDLParameterGridView : NSView
@property (nonatomic, weak) IBOutlet id<RDLParameterGridViewDelegate> delegate;
@property (nonatomic, copy) RDLParameterLayout *layout;
// Drawn dimmed, as Report Builder shows a hidden parameter.
@property (nonatomic, copy) NSSet<NSString *> *hiddenNames;
// NSNotFound for none.
@property (nonatomic, assign) NSUInteger selectedColumn, selectedRow;
- (void)selectColumn:(NSUInteger)column row:(NSUInteger)row;
// The parameter in the selected cell; nil when it is empty or none is selected.
- (NSString *)selectedParameterName;
- (NSRect)rectOfColumn:(NSUInteger)column row:(NSUInteger)row;
// NO outside the grid.
- (BOOL)getColumn:(NSUInteger *)column row:(NSUInteger *)row atPoint:(NSPoint)point;
// All rows showing.
- (CGFloat)fittingHeight;
@end
