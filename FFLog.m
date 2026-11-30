#import "FFLog.h"

static NSLock *gLock;

NSString *FFLogPath(void) {
    NSString *dir = @"/var/mobile/Library/Logs";
    if (![[NSFileManager defaultManager] fileExistsAtPath:dir]) {
        dir = NSTemporaryDirectory();
    }
    return [dir stringByAppendingPathComponent:@"ffexternal.log"];
}

void FFLog(NSString *fmt, ...) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gLock = [NSLock new]; });

    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);

    NSLog(@"[FF] %@", msg);

    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [NSDate date], msg];
    [gLock lock];
    NSString *path = FFLogPath();
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) {
        [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    } else {
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    }
    [gLock unlock];
}
