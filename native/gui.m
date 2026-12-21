#import <AppKit/AppKit.h>

extern void pm_free(char *);
extern char *pm_refresh(void);
extern size_t pm_count(void);
extern char *pm_field(size_t, int);
extern char *pm_action(int, const char *);
extern const unsigned char *pm_icon_data(size_t *);

static NSString *take_string(char *value) {
    if (!value) return @"";
    NSString *text = [NSString stringWithUTF8String:value] ?: @"";
    pm_free(value);
    return text;
}

static NSImage *symbol(NSString *name, NSString *description) {
    return [NSImage imageWithSystemSymbolName:name accessibilityDescription:description];
}

@interface ProjectWindow : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate>
@property(strong) NSWindow *window;
@property(strong) NSTableView *table;
@property(strong) NSSearchField *search;
@property(strong) NSTextField *status;
@property(strong) NSTextField *empty;
@property(strong) NSButton *openButton;
@property(strong) NSButton *removeButton;
@property NSInteger defaultOpener;
@property(strong) NSMutableArray<NSDictionary *> *rows;
@property(strong) NSMutableArray<NSDictionary *> *visible;
@end

@implementation ProjectWindow
- (void)alert:(NSString *)message {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Project Manager";
    alert.informativeText = message;
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
}
- (BOOL)check:(char *)error {
    if (!error) return YES;
    [self alert:take_string(error)];
    return NO;
}
- (void)updateSelection {
    BOOL selected = self.table.selectedRow >= 0 && self.table.selectedRow < self.visible.count;
    self.openButton.enabled = selected;
    self.removeButton.enabled = selected;
}
- (void)filter {
    NSString *query = self.search.stringValue;
    [self.visible removeAllObjects];
    for (NSDictionary *row in self.rows) {
        if (!query.length || [row[@"name"] rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [row[@"path"] rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound)
            [self.visible addObject:row];
    }
    [self.table reloadData];
    self.status.stringValue = query.length
        ? [NSString stringWithFormat:@"%lu of %lu projects", (unsigned long)self.visible.count, (unsigned long)self.rows.count]
        : [NSString stringWithFormat:@"%lu projects", (unsigned long)self.rows.count];
    self.empty.hidden = self.visible.count > 0;
    self.empty.stringValue = query.length ? @"No matching projects" : @"No projects yet. Scan a folder to get started.";
    if (query.length && self.visible.count) {
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        [self.table scrollRowToVisible:0];
    }
    [self updateSelection];
}
- (void)refresh {
    if (![self check:pm_refresh()]) return;
    [self.rows removeAllObjects];
    for (size_t i = 0; i < pm_count(); i++) {
        NSString *name = take_string(pm_field(i, 0));
        NSString *path = take_string(pm_field(i, 1));
        [self.rows addObject:@{@"name": name, @"path": path}];
    }
    [self filter];
}
- (void)controlTextDidChange:(NSNotification *)notification { [self filter]; }
- (void)controlTextDidBeginEditing:(NSNotification *)notification {
    if (self.visible.count && self.table.selectedRow < 0)
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
}
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)selector {
    if (control != self.search) return NO;
    if (selector == @selector(moveDown:) || selector == @selector(moveUp:)) {
        if (!self.visible.count) return YES;
        NSInteger row = self.table.selectedRow;
        if (row < 0) row = 0;
        else row = MAX(0, MIN((NSInteger)self.visible.count - 1, row + (selector == @selector(moveDown:) ? 1 : -1)));
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        [self.table scrollRowToVisible:row];
        return YES;
    }
    if (selector == @selector(insertNewline:)) {
        [self openProject:self];
        return YES;
    }
    return NO;
}
- (NSAttributedString *)highlight:(NSString *)value font:(NSFont *)font color:(NSColor *)color {
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:value
        attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: color}];
    NSString *query = self.search.stringValue;
    if (query.length) {
        NSRange remaining = NSMakeRange(0, value.length);
        while (remaining.length) {
            NSRange match = [value rangeOfString:query options:NSCaseInsensitiveSearch range:remaining];
            if (match.location == NSNotFound || !match.length) break;
            [text addAttribute:NSBackgroundColorAttributeName value:[NSColor.controlAccentColor colorWithAlphaComponent:0.28] range:match];
            NSUInteger next = NSMaxRange(match);
            remaining = NSMakeRange(next, value.length - next);
        }
    }
    return text;
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView { return self.visible.count; }
- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSTableCellView *cell = [tableView makeViewWithIdentifier:@"projectCell" owner:self];
    if (!cell) {
        cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, tableView.bounds.size.width, 58)];
        cell.identifier = @"projectCell";
        NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(12, 13, 30, 30)];
        icon.image = symbol(@"folder.fill", @"Project folder");
        icon.contentTintColor = NSColor.controlAccentColor;
        icon.imageScaling = NSImageScaleProportionallyUpOrDown;
        [cell addSubview:icon];
        NSTextField *name = [NSTextField labelWithString:@""];
        name.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
        name.frame = NSMakeRect(54, 29, cell.bounds.size.width - 68, 20);
        name.autoresizingMask = NSViewWidthSizable;
        name.lineBreakMode = NSLineBreakByTruncatingTail;
        name.tag = 10;
        [cell addSubview:name];
        NSTextField *path = [NSTextField labelWithString:@""];
        path.font = [NSFont systemFontOfSize:12];
        path.textColor = NSColor.secondaryLabelColor;
        path.frame = NSMakeRect(54, 8, cell.bounds.size.width - 68, 18);
        path.autoresizingMask = NSViewWidthSizable;
        path.lineBreakMode = NSLineBreakByTruncatingMiddle;
        path.tag = 11;
        [cell addSubview:path];
        cell.textField = name;
        cell.imageView = icon;
    }
    NSDictionary *project = self.visible[row];
    cell.textField.attributedStringValue = [self highlight:project[@"name"]
        font:[NSFont systemFontOfSize:14 weight:NSFontWeightSemibold] color:NSColor.labelColor];
    NSTextField *path = [cell viewWithTag:11];
    path.attributedStringValue = [self highlight:project[@"path"]
        font:[NSFont systemFontOfSize:12] color:NSColor.secondaryLabelColor];
    cell.toolTip = project[@"path"];
    return cell;
}
- (void)tableViewSelectionDidChange:(NSNotification *)notification { [self updateSelection]; }
- (NSString *)selectedPath {
    NSInteger row = self.table.selectedRow;
    if (row < 0 || row >= self.visible.count) return nil;
    return self.visible[row][@"path"];
}
- (void)openProject:(id)sender {
    NSString *path = [self selectedPath];
    if (path) [self check:pm_action((int)self.defaultOpener, path.UTF8String)];
}
- (NSString *)openerName:(NSInteger)opener {
    if (opener == 5) return @"VS Code";
    if (opener == 6) return @"Terminal";
    return @"Zed";
}
- (NSString *)openerSymbol:(NSInteger)opener {
    if (opener == 5) return @"chevron.left.forwardslash.chevron.right";
    if (opener == 6) return @"terminal";
    return @"square.stack.3d.up";
}
- (void)updateDefault {
    self.openButton.title = [@"Open in " stringByAppendingString:[self openerName:self.defaultOpener]];
    self.openButton.image = symbol([self openerSymbol:self.defaultOpener], [self openerName:self.defaultOpener]);
    self.openButton.imagePosition = NSImageLeading;
    self.openButton.toolTip = @"Open with the default application. Press ⌘O for alternatives.";
}
- (void)openWith:(NSMenuItem *)item {
    NSString *path = [self selectedPath];
    if (path) [self check:pm_action((int)item.tag, path.UTF8String)];
}
- (void)chooseDefaultOpener:(NSMenuItem *)item {
    self.defaultOpener = item.tag;
    [[NSUserDefaults standardUserDefaults] setInteger:self.defaultOpener forKey:@"DefaultOpener"];
    [self updateDefault];
}
- (NSMenu *)openerMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Open With"];
    NSMenu *defaults = [[NSMenu alloc] initWithTitle:@"Default Open App"];
    for (NSNumber *number in @[@3, @5, @6]) {
        NSInteger tag = number.integerValue;
        NSString *name = [self openerName:tag];
        NSMenuItem *item = [menu addItemWithTitle:name action:@selector(openWith:) keyEquivalent:@""];
        item.target = self;
        item.tag = tag;
        item.image = symbol([self openerSymbol:tag], name);
        NSMenuItem *choice = [defaults addItemWithTitle:name action:@selector(chooseDefaultOpener:) keyEquivalent:@""];
        choice.target = self;
        choice.tag = tag;
        choice.state = tag == self.defaultOpener ? NSControlStateValueOn : NSControlStateValueOff;
    }
    [menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *settings = [menu addItemWithTitle:@"Default Open App" action:nil keyEquivalent:@""];
    settings.submenu = defaults;
    return menu;
}
- (void)showOpenWith:(id)sender {
    if (![self selectedPath]) return;
    NSMenu *menu = [self openerMenu];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMinX(self.openButton.frame), NSMinY(self.openButton.frame))
        inView:self.window.contentView];
}
- (void)removeProject:(id)sender {
    NSString *path = [self selectedPath];
    if (!path) return;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Remove this project from the list?";
    alert.informativeText = @"The project folder will remain on disk.";
    [alert addButtonWithTitle:@"Remove"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] == NSAlertFirstButtonReturn && [self check:pm_action(2, path.UTF8String)]) [self refresh];
}
- (void)chooseFolder:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = NO;
    panel.allowsMultipleSelection = NO;
    BOOL scanning = [sender tag] == 1;
    panel.prompt = scanning ? @"Scan" : @"Add";
    panel.message = scanning ? @"Find Git projects inside this folder." : @"Save a project folder.";
    if ([panel runModal] == NSModalResponseOK) {
        if ([self check:pm_action(scanning ? 1 : 0, panel.URL.path.UTF8String)]) [self refresh];
    }
}
- (void)focusSearch:(id)sender { [self.window makeFirstResponder:self.search]; }
- (void)refreshAction:(id)sender { [self refresh]; }
- (void)rescanAction:(id)sender {
    if ([self check:pm_action(4, "")]) [self refresh];
}
- (NSButton *)button:(NSString *)title action:(SEL)action tag:(NSInteger)tag {
    NSButton *button = [NSButton buttonWithTitle:title target:self action:action];
    button.bezelStyle = NSBezelStyleRounded;
    button.tag = tag;
    NSDictionary *symbols = @{@"Scan folder": @"folder.badge.plus", @"Add folder": @"plus.circle",
        @"Remove": @"trash", @"Rescan": @"arrow.clockwise"};
    if (symbols[title]) {
        button.image = symbol(symbols[title], title);
        button.imagePosition = NSImageLeading;
    }
    [button sizeToFit];
    return button;
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSInteger savedOpener = [[NSUserDefaults standardUserDefaults] integerForKey:@"DefaultOpener"];
    self.defaultOpener = (savedOpener == 5 || savedOpener == 6) ? savedOpener : 3;
    self.rows = [NSMutableArray array];
    self.visible = [NSMutableArray array];
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 540)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Zed Project Manager";
    self.window.titlebarAppearsTransparent = YES;
    self.window.titleVisibility = NSWindowTitleHidden;
    self.window.minSize = NSMakeSize(780, 380);
    self.window.delegate = self;
    [self.window center];
    NSView *content = self.window.contentView;

    NSImageView *brand = [[NSImageView alloc] initWithFrame:NSMakeRect(24, 468, 38, 38)];
    brand.image = symbol(@"square.stack.3d.up.fill", @"Project Manager");
    brand.contentTintColor = NSColor.controlAccentColor;
    brand.autoresizingMask = NSViewMinYMargin;
    [content addSubview:brand];
    NSTextField *title = [NSTextField labelWithString:@"Project Manager"];
    title.font = [NSFont systemFontOfSize:24 weight:NSFontWeightBold];
    title.frame = NSMakeRect(74, 484, 330, 30);
    title.autoresizingMask = NSViewMinYMargin;
    [content addSubview:title];
    NSTextField *subtitle = [NSTextField labelWithString:@"Your projects, ready to open in Zed."];
    subtitle.font = [NSFont systemFontOfSize:13];
    subtitle.textColor = NSColor.secondaryLabelColor;
    subtitle.frame = NSMakeRect(75, 463, 365, 19);
    subtitle.autoresizingMask = NSViewMinYMargin;
    [content addSubview:subtitle];

    self.search = [[NSSearchField alloc] initWithFrame:NSMakeRect(515, 473, 260, 30)];
    self.search.placeholderString = @"Search projects  ⌘F";
    self.search.autoresizingMask = NSViewMinXMargin | NSViewMinYMargin;
    self.search.delegate = self;
    [content addSubview:self.search];

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(24, 74, 752, 373)];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSBezelBorder;
    self.table = [[NSTableView alloc] initWithFrame:scroll.bounds];
    self.table.headerView = nil;
    self.table.rowHeight = 58;
    self.table.intercellSpacing = NSMakeSize(0, 2);
    self.table.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.target = self;
    self.table.doubleAction = @selector(openProject:);
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"project"];
    column.width = 748;
    column.resizingMask = NSTableColumnAutoresizingMask;
    [self.table addTableColumn:column];
    self.table.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    scroll.documentView = self.table;
    [content addSubview:scroll];
    self.empty = [NSTextField labelWithString:@""];
    self.empty.font = [NSFont systemFontOfSize:14];
    self.empty.textColor = NSColor.secondaryLabelColor;
    self.empty.alignment = NSTextAlignmentCenter;
    self.empty.frame = NSMakeRect(80, 250, 640, 24);
    self.empty.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin | NSViewMaxYMargin;
    [content addSubview:self.empty];

    NSButton *scan = [self button:@"Scan folder" action:@selector(chooseFolder:) tag:1];
    scan.frame = NSMakeRect(16, 20, 124, 32);
    [content addSubview:scan];
    NSButton *add = [self button:@"Add folder" action:@selector(chooseFolder:) tag:0];
    add.frame = NSMakeRect(142, 20, 112, 32);
    [content addSubview:add];
    self.removeButton = [self button:@"Remove" action:@selector(removeProject:) tag:0];
    self.removeButton.frame = NSMakeRect(256, 20, 100, 32);
    [content addSubview:self.removeButton];
    NSButton *rescan = [self button:@"Rescan" action:@selector(rescanAction:) tag:0];
    rescan.frame = NSMakeRect(358, 20, 96, 32);
    rescan.toolTip = @"Scan previously selected folders for new Git projects";
    [content addSubview:rescan];
    self.status = [NSTextField labelWithString:@""];
    self.status.font = [NSFont systemFontOfSize:12];
    self.status.textColor = NSColor.secondaryLabelColor;
    self.status.alignment = NSTextAlignmentCenter;
    self.status.frame = NSMakeRect(458, 26, 122, 20);
    self.status.autoresizingMask = NSViewWidthSizable;
    [content addSubview:self.status];
    self.openButton = [self button:@"Open in Zed" action:@selector(openProject:) tag:0];
    self.openButton.bezelColor = NSColor.controlAccentColor;
    self.openButton.frame = NSMakeRect(626, 20, 150, 32);
    self.openButton.autoresizingMask = NSViewMinXMargin;
    self.openButton.keyEquivalent = @"\r";
    [content addSubview:self.openButton];
    [self updateDefault];
    NSButton *alternatives = [NSButton buttonWithImage:symbol(@"ellipsis", @"Open With")
        target:self action:@selector(showOpenWith:)];
    alternatives.bezelStyle = NSBezelStyleRounded;
    alternatives.frame = NSMakeRect(590, 20, 34, 32);
    alternatives.autoresizingMask = NSViewMinXMargin;
    alternatives.toolTip = @"Open With (⌘O)";
    [content addSubview:alternatives];
    [self refresh];
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:self.search];
    [NSApp activateIgnoringOtherApps:YES];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return YES; }
@end

void pm_gui_run(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        size_t iconLength = 0;
        const unsigned char *iconBytes = pm_icon_data(&iconLength);
        NSImage *icon = [[NSImage alloc] initWithData:[NSData dataWithBytes:iconBytes length:iconLength]];
        if (icon) app.applicationIconImage = icon;
        __attribute__((objc_precise_lifetime)) ProjectWindow *delegate = [[ProjectWindow alloc] init];
        app.delegate = delegate;
        NSMenu *menu = [[NSMenu alloc] init];
        NSMenuItem *appItem = [[NSMenuItem alloc] init];
        NSMenu *appMenu = [[NSMenu alloc] initWithTitle:@"Project Manager"];
        [appMenu addItemWithTitle:@"Quit Project Manager" action:@selector(terminate:) keyEquivalent:@"q"];
        appItem.submenu = appMenu;
        [menu addItem:appItem];
        NSMenuItem *editItem = [[NSMenuItem alloc] init];
        NSMenu *edit = [[NSMenu alloc] initWithTitle:@"Edit"];
        [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
        [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
        [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
        [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
        [edit addItem:[NSMenuItem separatorItem]];
        NSMenuItem *find = [edit addItemWithTitle:@"Search Projects" action:@selector(focusSearch:) keyEquivalent:@"f"];
        find.target = delegate;
        editItem.submenu = edit;
        [menu addItem:editItem];
        NSMenuItem *projectItem = [[NSMenuItem alloc] init];
        NSMenu *projects = [[NSMenu alloc] initWithTitle:@"Project"];
        NSMenuItem *openWith = [projects addItemWithTitle:@"Open With…" action:@selector(showOpenWith:) keyEquivalent:@"o"];
        openWith.target = delegate;
        projectItem.submenu = projects;
        [menu addItem:projectItem];
        app.mainMenu = menu;
        [app run];
    }
}
