/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLParameterPrompts.h"
#import "RDLDocument.h"
#import "RDLKit.h"

static const CGFloat kPromptWidth = 220;
static const CGFloat kPromptGap = 20;
static const CGFloat kPromptLeft = 10;

@interface RDLParameterPrompts () <NSTextFieldDelegate, NSTextViewDelegate>
@end

@implementation RDLParameterPrompts {
  BOOL _reloading;
  NSMutableArray<NSButton *> *_choiceButtons;
  NSMutableArray<NSString *> *_choiceValues;
  NSMapTable<NSTextView *, NSNumber *> *_valueLists;
  NSMutableDictionary<NSNumber *, NSDatePicker *> *_datePickers;
  NSMutableDictionary<NSNumber *, NSButton *> *_dateBoxes;
}

- (instancetype)initWithFrame:(NSRect)frame document:(RDLDocument *)document {
  self = [super initWithFrame:frame];
  if (self)
    self.document = document;
  return self;
}

- (void)setDocument:(RDLDocument *)document {
  _document = document;
  [self reload];
}

// Laid out top-down.
- (BOOL)isFlipped {
  return YES;
}

#pragma mark - What a value looks like

// Dates in ISO form, which DateTime parameters read back whatever the culture; else as CStr writes it.
static NSString *RDLParameterValueText(id value) {
  if ([value isKindOfClass:[NSDate class]]) {
    NSDateFormatter *iso = [[NSDateFormatter alloc] init];
    iso.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    iso.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss";
    return [iso stringFromDate:value];
  }
  return value ? [RDLExpression formatValue:value format:nil language:nil] : @"";
}

// nil unless ISO form, with or without time.
static NSDate *RDLParameterDateOfText(NSString *text) {
  if ([text length] == 0)
    return nil;
  NSDateFormatter *iso = [[NSDateFormatter alloc] init];
  iso.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  for (NSString *format in @[ @"yyyy-MM-dd'T'HH:mm:ss", @"yyyy-MM-dd'T'HH:mm", @"yyyy-MM-dd" ]) {
    iso.dateFormat = format;
    NSDate *date = [iso dateFromString:text];
    if (date)
      return date;
  }
  return nil;
}

static BOOL RDLParameterDateHasTime(NSDate *date) {
  NSDateComponents *parts =
      [[NSCalendar currentCalendar] components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond
                                      fromDate:date];
  return parts.hour || parts.minute || parts.second;
}

// A later parameter's dataset filters may read the one that changed.
static BOOL RDLLaterParameterReadsADataSet(NSArray<RDLParameter *> *parameters, NSInteger index) {
  for (NSUInteger i = (NSUInteger)index + 1; i < [parameters count]; i++)
    if (parameters[i].validValuesReference || parameters[i].defaultValuesReference)
      return YES;
  return NO;
}

- (NSTextField *)label:(NSString *)t frame:(NSRect)f {
  NSTextField *l = [[NSTextField alloc] initWithFrame:f];
  [l setBezeled:NO];
  [l setDrawsBackground:NO];
  [l setEditable:NO];
  [l setSelectable:NO];
  [l setStringValue:t];
  [l setFont:[NSFont boldSystemFontOfSize:10]];
  return l;
}

#pragma mark - Building the controls

// Hidden or prompt-less parameters can't be given a value.
- (NSArray<RDLParameter *> *)asked {
  NSMutableArray<RDLParameter *> *asked = [NSMutableArray array];
  for (RDLParameter *p in _document.report.parameters)
    if (!p.hidden && p.prompt != nil)
      [asked addObject:p];
  return asked;
}

- (NSUInteger)askedCount {
  return [[self asked] count];
}

- (CGFloat)reload {
  // Not a notification guard: tearing down subviews can end a field edit, which calls -paramChanged: mid-rebuild.
  if (_reloading)
    return NSHeight(self.frame);
  _reloading = YES;
  _choiceButtons = [NSMutableArray array];
  _choiceValues = [NSMutableArray array];
  _valueLists = [NSMapTable strongToStrongObjectsMapTable];
  _datePickers = [NSMutableDictionary dictionary];
  _dateBoxes = [NSMutableDictionary dictionary];
  for (NSView *v in [self.subviews copy])
    [v removeFromSuperview];
  RDLDocument *doc = _document;
  RDLReport *report = doc.report;
  NSArray<RDLParameter *> *asked = [self asked];
  RDLParameterValues *resolved = [doc parameterValues];
  CGFloat right = 0, deepest = 0;
  if (_followsLayout) {
    // Rows with nothing to ask take no room; columns keep their places, as in ReportViewer's pane.
    RDLParameterLayout *layout = [report placedParameterLayout];
    for (NSUInteger row = 0; row < layout.numberOfRows; row++) {
      CGFloat top = deepest, bottom = deepest;
      for (NSUInteger column = 0; column < layout.numberOfColumns; column++) {
        RDLParameter *p = [report parameterNamed:[layout parameterNameAtColumn:column row:row]];
        if (p == nil || [asked indexOfObjectIdenticalTo:p] == NSNotFound)
          continue;
        CGFloat x = kPromptLeft + (CGFloat)column * (kPromptWidth + kPromptGap);
        bottom = MAX(bottom, [self addPromptOf:p state:[resolved valueNamed:p.name] atX:x atY:top]);
        right = MAX(right, x + kPromptWidth + kPromptLeft);
      }
      deepest = bottom;
    }
  } else {
    for (RDLParameter *p in asked)
      deepest = [self addPromptOf:p state:[resolved valueNamed:p.name] atX:kPromptLeft atY:deepest];
    right = [asked count] ? kPromptLeft + kPromptWidth + kPromptLeft : 0;
  }
  [self setFrameSize:NSMakeSize(MAX(right, NSWidth(self.frame)), deepest)];
  _reloading = NO;
  return deepest;
}

// Its label, its control and any problem below; returns the next prompt's y.
- (CGFloat)addPromptOf:(RDLParameter *)p state:(RDLParameterValue *)state atX:(CGFloat)x atY:(CGFloat)y {
  RDLDocument *doc = _document;
  NSInteger tag = (NSInteger)[doc.report.parameters indexOfObjectIdenticalTo:p];
    NSString *prompt = [p.prompt length] ? p.prompt : (p.name ?: @"");
    NSTextField *l = [self label:prompt frame:NSMakeRect(x, y, kPromptWidth, 14)];
    [l setFont:[NSFont userFontOfSize:10]];
    [l setToolTip:[NSString stringWithFormat:@"Parameters!%@.Value — %@%@", p.name ?: @"",
                                             RDLStringFromParameterDataType(p.dataType)
                                                 ?: @"String",
                                             p.multiValue ? @", one of several" : @""]];
    [self addSubview:l];
    y += 16;
    NSString *current = doc.paramValues[p.name] ?: RDLParameterValueText(state.value);
    if (p.multiValue) {
      y = [self addSeveralValuesOf:p state:state tag:tag atX:x atY:y];
    } else if (state.validValues) {
      // ValidValues are chosen, not typed, so a typo can't render an empty report.
      NSPopUpButton *pop =
          [[NSPopUpButton alloc] initWithFrame:NSMakeRect(x, y, kPromptWidth, 22) pullsDown:NO];
      for (RDLParameterChoice *choice in state.validValues) {
        [pop addItemWithTitle:choice.label ?: RDLParameterValueText(choice.value)];
        [[pop lastItem] setRepresentedObject:RDLParameterValueText(choice.value)];
      }
      NSInteger chosen = [pop indexOfItemWithRepresentedObject:current];
      if (chosen >= 0)
        [pop selectItemAtIndex:chosen];
      [pop setTag:tag];
      [pop setTarget:self];
      [pop setAction:@selector(paramChanged:)];
      [self addSubview:pop];
      y += 28;
    } else if (p.dataType == RDLParameterDataTypeDateTime) {
      y = [self addDateOf:p current:current tag:tag atX:x atY:y];
    } else {
      NSTextField *f = [[NSTextField alloc] initWithFrame:NSMakeRect(x, y, kPromptWidth, 22)];
      // An expression default shows its source.
      [f setStringValue:current];
      [f setTag:tag];
      [f setDelegate:self];
      [f setTarget:self];
      [f setAction:@selector(paramChanged:)];
      [self addSubview:f];
      y += 28;
    }
    if (state.problem != RDLParameterProblemUnspecified) {
      NSTextField *problem =
          [self label:state.problemDescription ?: @"" frame:NSMakeRect(x, y - 4, kPromptWidth, 26)];
      [problem setFont:[NSFont userFontOfSize:9]];
      [problem setTextColor:[NSColor systemRedColor]];
      [[problem cell] setWraps:YES];
      [self addSubview:problem];
      y += 26;
    }
  return y;
}

// A nullable date has a checkbox; unticked, the parameter has no value. Returns the next control's y.
- (CGFloat)addDateOf:(RDLParameter *)p current:(NSString *)current tag:(NSInteger)tag atX:(CGFloat)x atY:(CGFloat)y {
  NSDate *date = RDLParameterDateOfText(current);
  CGFloat left = x;
  if (p.nullable) {
    NSButton *box = [[NSButton alloc] initWithFrame:NSMakeRect(x, y + 2, 20, 18)];
    [box setButtonType:NSSwitchButton];
    [box setTitle:@""];
    [box setState:date ? NSOnState : NSOffState];
    [box setToolTip:@"Given: ticked; none: not ticked"];
    [box setTag:tag];
    [box setTarget:self];
    [box setAction:@selector(dateBoxClicked:)];
    [self addSubview:box];
    _dateBoxes[@(tag)] = box;
    left += 22;
  }
  NSDatePicker *picker = [[NSDatePicker alloc] initWithFrame:NSMakeRect(left, y, kPromptWidth - (left - x), 22)];
  [picker setDatePickerStyle:NSTextFieldAndStepperDatePickerStyle];
  [picker setDatePickerElements:date && RDLParameterDateHasTime(date)
                                    ? NSYearMonthDayDatePickerElementFlag | NSHourMinuteDatePickerElementFlag
                                    : NSYearMonthDayDatePickerElementFlag];
  [picker setDateValue:date ?: [NSDate date]];
  [picker setEnabled:date != nil || !p.nullable];
  [picker setTag:tag];
  [picker setTarget:self];
  [picker setAction:@selector(dateChanged:)];
  [self addSubview:picker];
  _datePickers[@(tag)] = picker;
  return y + 28;
}

- (void)dateChanged:(NSDatePicker *)sender {
  [self giveDateOf:[sender tag]];
}

- (void)dateBoxClicked:(NSButton *)sender {
  NSDatePicker *picker = _datePickers[@([sender tag])];
  [picker setEnabled:[sender state] == NSOnState];
  [self giveDateOf:[sender tag]];
}

- (void)giveDateOf:(NSInteger)tag {
  if (_reloading)
    return;
  NSArray *params = _document.report.parameters;
  if (tag < 0 || tag >= (NSInteger)[params count])
    return;
  NSButton *box = _dateBoxes[@(tag)];
  NSDatePicker *picker = _datePickers[@(tag)];
  NSString *value = box && [box state] != NSOnState ? @"" : RDLParameterValueText([picker dateValue]);
  _applying = YES;
  [_document setParamValue:value forName:[params[tag] name]];
  _applying = NO;
  if (RDLLaterParameterReadsADataSet(params, tag))
    [self rebuildSoon];
}

// Checkboxes per valid value, or a list one per line, as a report server asks. Returns the next control's y.
- (CGFloat)addSeveralValuesOf:(RDLParameter *)p
                        state:(RDLParameterValue *)state
                          tag:(NSInteger)tag
                          atX:(CGFloat)x
                          atY:(CGFloat)y {
  NSArray<NSString *> *current = _document.multiParamValues[p.name];
  if (current == nil) {
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    id value = state.value;
    for (id each in [value isKindOfClass:[NSArray class]] ? value : (value ? @[ value ] : @[]))
      [texts addObject:RDLParameterValueText(each)];
    current = texts;
  }
  if (state.validValues) {
    for (RDLParameterChoice *choice in state.validValues) {
      NSString *text = RDLParameterValueText(choice.value);
      NSButton *box = [[NSButton alloc] initWithFrame:NSMakeRect(x, y, kPromptWidth, 18)];
      [box setButtonType:NSSwitchButton];
      [box setTitle:choice.label ?: text];
      [box setFont:[NSFont userFontOfSize:11]];
      [box setState:[current containsObject:text] ? NSOnState : NSOffState];
      [box setTag:tag];
      [box setTarget:self];
      [box setAction:@selector(severalValuesChanged:)];
      [self addSubview:box];
      [_choiceButtons addObject:box];
      [_choiceValues addObject:text];
      y += 20;
    }
    return y + 8;
  }
  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(x, y, kPromptWidth, 60)];
  [scroll setBorderType:NSBezelBorder];
  [scroll setHasVerticalScroller:YES];
  NSTextView *list = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, kPromptWidth - 16, 60)];
  [list setRichText:NO];
  [list setFont:[NSFont userFontOfSize:11]];
  [list setString:[current componentsJoinedByString:@"\n"]];
  [list setDelegate:self];
  [list setToolTip:@"One value a line"];
  [scroll setDocumentView:list];
  [self addSubview:scroll];
  [_valueLists setObject:@(tag) forKey:list];
  return y + 66;
}

#pragma mark - Giving a value

// Rebuilding while a popup is in use made its choice look as though it hadn't taken.
- (void)rebuildSoon {
  if (_whenValueGiven)
    [self performSelector:@selector(callWhenValueGiven) withObject:nil afterDelay:0];
  else
    [self performSelector:@selector(reload) withObject:nil afterDelay:0];
}

- (void)callWhenValueGiven {
  if (_whenValueGiven)
    _whenValueGiven();
}

- (void)severalValuesChanged:(id)sender {
  if (_reloading)
    return;
  NSArray<RDLParameter *> *params = _document.report.parameters;
  NSMutableArray<NSString *> *values = [NSMutableArray array];
  NSInteger i = -1;
  if ([sender isKindOfClass:[NSTextView class]]) {
    NSNumber *tag = [_valueLists objectForKey:sender];
    if (tag == nil)
      return;
    i = [tag integerValue];
    for (NSString *line in [[(NSTextView *)sender string] componentsSeparatedByString:@"\n"]) {
      NSString *value = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      if ([value length])
        [values addObject:value];
    }
  } else if ([sender isKindOfClass:[NSButton class]]) {
    i = [(NSButton *)sender tag];
    for (NSUInteger b = 0; b < [_choiceButtons count]; b++)
      if ([_choiceButtons[b] tag] == i && [_choiceButtons[b] state] == NSOnState)
        [values addObject:_choiceValues[b]];
  }
  if (i < 0 || i >= (NSInteger)[params count])
    return;
  _applying = YES;
  [_document setParamValues:values forName:[params[(NSUInteger)i] name]];
  _applying = NO;
  if (RDLLaterParameterReadsADataSet(params, i))
    [self rebuildSoon];
}

- (void)textDidEndEditing:(NSNotification *)note {
  [self severalValuesChanged:[note object]];
  [self rebuildSoon];
}

- (void)paramChanged:(NSControl *)sender {
  if (_reloading)
    return;
  NSArray *params = _document.report.parameters;
  NSInteger i = [sender tag];
  if (i < 0 || i >= (NSInteger)[params count])
    return;
  BOOL chosen = [sender isKindOfClass:[NSPopUpButton class]];
  NSString *value = chosen ? ([[(NSPopUpButton *)sender selectedItem] representedObject]
                                  ?: [(NSPopUpButton *)sender titleOfSelectedItem])
                           : [sender stringValue];
  _applying = YES;
  [_document setParamValue:value forName:[params[i] name]];
  _applying = NO;
  if (chosen && RDLLaterParameterReadsADataSet(params, i))
    [self rebuildSoon];
}

// Applied as typed; nothing is rebuilt meanwhile, so the field keeps its caret.
- (void)controlTextDidChange:(NSNotification *)note {
  id sender = [note object];
  if ([sender isKindOfClass:[NSControl class]])
    [self paramChanged:sender];
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
  id sender = [note object];
  if ([sender isKindOfClass:[NSTextField class]]) {
    [self paramChanged:sender];
    [self rebuildSoon];
  }
}

@end
