/**
 * Force Quits the process with a small delay and padding for the console.
 */
export default function quitProcess(code = 0): never {
    //Process.exit will not quit if there are listeners on exit
    process.removeAllListeners('SIGHUP');
    process.removeAllListeners('SIGINT');
    process.removeAllListeners('SIGTERM');

    //Hacky solution to guarantee the error is flushed 
    //before fxserver double prints the exit code
    process.stdout.write('\n');
    process.stdout.write('\n');

    //This will make the process hang for 100ms before exiting
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 100);
    //FXServer 38790+ (linux): process.exit only tears down the node runtime and
    //leaves the host process idling forever, so end the whole process instead.
    //The signal listeners were removed above, so the default action applies.
    if (process.platform === 'linux') {
        process.kill(process.pid, code === 0 ? 'SIGTERM' : 'SIGKILL');
    }
    process.exit(code);
}
