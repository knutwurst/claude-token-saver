// Headless export for token-lean analysis: writes function list, strings with xrefs
// and decompiled C to files, so Claude searches them instead of asking Ghidra per call.
// Args: <outDir> [functionNameRegex]   (no regex = all non-external, non-thunk functions)
//@category Export

import java.io.File;
import java.io.PrintWriter;
import java.util.LinkedHashSet;
import java.util.Set;
import java.util.regex.Pattern;

import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.Data;
import ghidra.program.model.listing.DataIterator;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.FunctionIterator;
import ghidra.program.model.symbol.Reference;

public class ExportForClaude extends GhidraScript {

    @Override
    public void run() throws Exception {
        String[] args = getScriptArgs();
        if (args.length < 1) {
            printerr("usage: ExportForClaude.java <outDir> [functionNameRegex]");
            return;
        }
        File out = new File(args[0]);
        File decompDir = new File(out, "decomp");
        decompDir.mkdirs();
        Pattern filter = args.length > 1 ? Pattern.compile(args[1]) : null;

        // functions.tsv: address, name, size, number of callers
        try (PrintWriter fw = new PrintWriter(new File(out, "functions.tsv"), "UTF-8")) {
            fw.println("address\tname\tsize\tcallers");
            FunctionIterator it = currentProgram.getFunctionManager().getFunctions(true);
            while (it.hasNext() && !monitor.isCancelled()) {
                Function f = it.next();
                if (f.isExternal() || f.isThunk()) continue;
                fw.println(f.getEntryPoint() + "\t" + f.getName(true) + "\t"
                        + f.getBody().getNumAddresses() + "\t" + f.getCallingFunctions(monitor).size());
            }
        }

        // strings.tsv: address, referencing functions, value (one line, truncated)
        try (PrintWriter sw = new PrintWriter(new File(out, "strings.tsv"), "UTF-8")) {
            sw.println("address\tused_by\tvalue");
            DataIterator di = currentProgram.getListing().getDefinedData(true);
            while (di.hasNext() && !monitor.isCancelled()) {
                Data d = di.next();
                if (!d.hasStringValue()) continue;
                String raw = d.getDefaultValueRepresentation();
                if (raw.length() < 5) continue; // skip empty and 1-2 char strings (quotes included)
                Set<String> users = new LinkedHashSet<>();
                for (Reference r : getReferencesTo(d.getAddress())) {
                    Function f = getFunctionContaining(r.getFromAddress());
                    users.add(f == null ? r.getFromAddress().toString() : f.getName(true));
                }
                String v = raw.replaceAll("[\\t\\r\\n]", " ");
                if (v.length() > 200) v = v.substring(0, 200) + "...";
                sw.println(d.getAddress() + "\t" + String.join(",", users) + "\t" + v);
            }
        }

        // decomp/<name>@<address>.c, one file per function
        DecompInterface ifc = new DecompInterface();
        ifc.openProgram(currentProgram);
        int done = 0, failed = 0;
        FunctionIterator it = currentProgram.getFunctionManager().getFunctions(true);
        while (it.hasNext() && !monitor.isCancelled()) {
            Function f = it.next();
            if (f.isExternal() || f.isThunk()) continue;
            if (filter != null && !filter.matcher(f.getName(true)).find()) continue;
            DecompileResults res = ifc.decompileFunction(f, 60, monitor);
            if (res == null || !res.decompileCompleted() || res.getDecompiledFunction() == null) {
                failed++;
                continue;
            }
            String file = f.getName(true).replaceAll("[^A-Za-z0-9_.-]", "_") + "@" + f.getEntryPoint() + ".c";
            try (PrintWriter cw = new PrintWriter(new File(decompDir, file), "UTF-8")) {
                cw.println("// " + f.getName(true) + " @ " + f.getEntryPoint());
                cw.print(res.getDecompiledFunction().getC());
            }
            done++;
        }
        ifc.dispose();
        println("ExportForClaude: decompiled=" + done + " failed=" + failed + " out=" + out.getAbsolutePath());
    }
}
