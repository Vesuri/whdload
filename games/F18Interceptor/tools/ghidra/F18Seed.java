// Seed the relocated image (tools/image.py, at $400000): disassemble and create a function at
// every address in tmp/ghidra/functions.txt (hex, one per line, optional name after a space).
//@category F18
import ghidra.app.script.GhidraScript;
import ghidra.app.cmd.disassemble.DisassembleCommand;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Function;
import ghidra.program.model.symbol.SourceType;
import java.io.*;

public class F18Seed extends GhidraScript {
    @Override
    public void run() throws Exception {
        String path = getScriptArgs().length > 0 ? getScriptArgs()[0] : "tmp/ghidra/functions.txt";
        int made = 0, named = 0;
        try (BufferedReader r = new BufferedReader(new FileReader(path))) {
            String line;
            while ((line = r.readLine()) != null) {
                line = line.trim();
                if (line.isEmpty() || line.startsWith("#")) continue;
                String[] f = line.split("\\s+", 2);
                Address a = toAddr(Long.parseLong(f[0], 16));
                if (getInstructionAt(a) == null) {
                    new DisassembleCommand(a, null, true).applyTo(currentProgram, monitor);
                }
                Function fn = getFunctionAt(a);
                if (fn == null) {
                    fn = createFunction(a, null);
                    if (fn != null) made++;
                }
                if (f.length > 1 && fn != null) {
                    fn.setName(f[1], SourceType.USER_DEFINED);
                    named++;
                }
            }
        }
        println("F18Seed: " + made + " functions created, " + named + " named");
    }
}
