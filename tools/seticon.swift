import AppKit
let img=NSImage(contentsOfFile:CommandLine.arguments[1])!
print(NSWorkspace.shared.setIcon(img, forFile:CommandLine.arguments[2], options:[]))
