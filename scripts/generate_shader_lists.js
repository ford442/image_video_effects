const fs = require('fs');
const path = require('path');

const DEFINITIONS_DIR = path.join(__dirname, '../shader_definitions');
const OUTPUT_DIR = path.join(__dirname, '../public/shader-lists');
const PUBLIC_DIR = path.join(__dirname, '../public');

// Optional absolute base for deploy/CDN builds (default: relative same-origin paths).
// Priority: --base-url= > SHADER_LIST_BASE_URL > REACT_APP_SHADER_BASE_URL > SHADER_BASE_URL (legacy).
const BASE_URL_ARG = process.argv.find((arg) => arg.startsWith('--base-url='));
const BASE_URL_VAL =
    BASE_URL_ARG?.split('=')[1] ||
    process.env.SHADER_LIST_BASE_URL ||
    process.env.REACT_APP_SHADER_BASE_URL ||
    process.env.SHADER_BASE_URL ||
    null;
const BASE_URL = BASE_URL_VAL ? BASE_URL_VAL.replace(/\/$/, '') : null;

// Ensure output directory exists
if (!fs.existsSync(OUTPUT_DIR)) {
    fs.mkdirSync(OUTPUT_DIR, { recursive: true });
}

// Global registry to track IDs and prevent duplicates
const seenIds = new Map(); // Map<id, category/filename>
const missingFiles = [];
const skippedDuplicates = [];
const invalidShaders = [];  // Shaders with fatal WGSL content errors
const warnShaders = [];     // Shaders with non-fatal WGSL content warnings
const skippedMultipassSecondaries = [];

/**
 * First pass: collect all definitions and ids referenced only as multipass secondaries.
 */
function collectMultipassSecondaryIds(definitionsDir) {
    const allDefs = [];
    const secondaryIds = new Set();

    const categories = fs.readdirSync(definitionsDir).sort().filter((file) => {
        return fs.statSync(path.join(definitionsDir, file)).isDirectory();
    });

    for (const dir of categories) {
        const dirPath = path.join(definitionsDir, dir);
        const files = fs.readdirSync(dirPath).sort().filter((f) => f.endsWith('.json'));
        for (const file of files) {
            const filePath = path.join(dirPath, file);
            try {
                let shaderDef = JSON.parse(fs.readFileSync(filePath, 'utf-8'));
                if (Array.isArray(shaderDef)) {
                    shaderDef = shaderDef.length > 0 ? shaderDef[0] : null;
                }
                if (shaderDef?.id) {
                    allDefs.push({ dir, file, shaderDef });
                }
            } catch (e) {
                console.warn(`Skipping ${filePath} during secondary scan: ${e.message}`);
            }
        }
    }

    for (const { shaderDef } of allDefs) {
        const primaryId = shaderDef.id;
        const multipass = shaderDef.multipass || {};

        if (multipass.nextShader) {
            secondaryIds.add(multipass.nextShader);
        }
        for (const pass of multipass.passes || []) {
            if (pass.file) {
                const stem = pass.file.replace(/\.wgsl$/i, '');
                if (stem && stem !== primaryId) secondaryIds.add(stem);
            }
        }
        for (const node of multipass.graph?.nodes || []) {
            if (node.entry && node.entry !== primaryId) {
                secondaryIds.add(node.entry);
            }
        }
    }

    return secondaryIds;
}

/**
 * Validates WGSL shader content for common issues that would cause runtime failures.
 * Returns { fatal: string|null, warnings: string[] }
 */
function validateWgslContent(wgslContent, id) {
    const warnings = [];

    // Fatal: empty file cannot be compiled
    if (wgslContent.trim().length === 0) {
        return { fatal: 'empty WGSL file', warnings };
    }

    // Fatal: missing @compute attribute means no compute entry point
    if (!/@compute/.test(wgslContent)) {
        return { fatal: 'missing @compute entry point', warnings };
    }

    // Fatal: missing fn main means the pipeline cannot be created
    if (!/fn main\s*\(/.test(wgslContent)) {
        return { fatal: 'missing fn main() entry point', warnings };
    }

    // Warning: flag uncommon workgroup sizes (renderer supports any, but these are typical)
    // Also allow (16,16,4) = 1024-invocation deep-workgroup shaders (requiresDeepWorkgroup flag)
    if (!/@workgroup_size\s*\(\s*(8|16|64|256)\s*,\s*(1|8|16)\s*,\s*1\s*\)/.test(wgslContent) &&
        !/@workgroup_size\s*\(\s*16\s*,\s*16\s*,\s*4\s*\)/.test(wgslContent)) {
        const ws = wgslContent.match(/@workgroup_size\s*\([^)]+\)/);
        const detail = ws ? `found ${ws[0]}` : 'no @workgroup_size attribute found';
        warnings.push(`unexpected workgroup_size: ${detail} (expected common sizes like 8x8x1 or 16x16x1)`);
    }

    // Warning: no textureStore means nothing will be written to the output texture
    if (!/textureStore\s*\(/.test(wgslContent)) {
        warnings.push('no textureStore call — output texture will not be written');
    }

    return { fatal: null, warnings };
}

console.log("Generating shader lists...");

const multipassSecondaryIds = fs.existsSync(DEFINITIONS_DIR)
    ? collectMultipassSecondaryIds(DEFINITIONS_DIR)
    : new Set();

if (fs.existsSync(DEFINITIONS_DIR)) {
    // Group shaders by their folder/directory name. The folder structure is the
    // single source of truth for categorization; the category field in shader
    // definitions is now ignored (and can be removed in a cleanup pass).
    const buckets = new Map(); // Map<category, Array<shaderDef>>

    // walk one level deep for json files
    const categories = fs.readdirSync(DEFINITIONS_DIR).sort().filter(file => {
        return fs.statSync(path.join(DEFINITIONS_DIR, file)).isDirectory();
    });

    categories.forEach(dir => {
        const dirPath = path.join(DEFINITIONS_DIR, dir);
        const files = fs.readdirSync(dirPath).sort().filter(f => f.endsWith('.json'));

        files.forEach(file => {
            const filePath = path.join(dirPath, file);
            const content = fs.readFileSync(filePath, 'utf-8');
            try {
                let shaderDef = JSON.parse(content);

                // Handle array-wrapped definitions (normalize to single object)
                if (Array.isArray(shaderDef)) {
                    if (shaderDef.length > 0) {
                        shaderDef = shaderDef[0];
                    } else {
                        console.warn(`Empty array in ${dir}/${file}`);
                        return;
                    }
                }

                const { id, url } = shaderDef;
                const category = dir; // folder name is the source of truth for categorization

                // Validate required fields
                if (!id) {
                    console.warn(`WARNING: Missing 'id' field in ${dir}/${file} - SKIPPING`);
                    return;
                }
                if (!url) {
                    console.warn(`WARNING: Missing 'url' field in ${dir}/${file} (shader: ${id}) - SKIPPING`);
                    return;
                }

                if (multipassSecondaryIds.has(id)) {
                    console.log(`Skipping multipass secondary '${id}' in ${dir}/${file}`);
                    skippedMultipassSecondaries.push({ id, file: `${dir}/${file}` });
                    return;
                }

                // 1. Check for Duplicate IDs
                if (seenIds.has(id)) {
                    console.warn(`WARNING: Duplicate ID '${id}' in ${dir}/${file}. (Already defined in ${seenIds.get(id)}) - SKIPPING`);
                    skippedDuplicates.push({ id, file: `${dir}/${file}`, original: seenIds.get(id) });
                    return;
                }

                // 2. Check for Missing WGSL File
                const wgslPath = path.join(PUBLIC_DIR, url);
                if (!fs.existsSync(wgslPath)) {
                    console.warn(`WARNING: Missing WGSL file for '${id}' in ${dir}/${file}. Expected at: ${wgslPath} - SKIPPING`);
                    missingFiles.push({ id, file: `${dir}/${file}`, path: url });
                    return;
                }

                // 3. Validate WGSL content for common runtime failures
                const wgslContent = fs.readFileSync(wgslPath, 'utf-8');
                const { fatal, warnings } = validateWgslContent(wgslContent, id);
                if (fatal) {
                    console.warn(`WARNING: Invalid WGSL for '${id}' in ${dir}/${file}: ${fatal} - SKIPPING`);
                    invalidShaders.push({ id, file: `${dir}/${file}`, reason: fatal });
                    return;
                }
                if (warnings.length > 0) {
                    warnings.forEach(w => console.warn(`WARNING: '${id}' (${dir}/${file}): ${w}`));
                    warnShaders.push({ id, file: `${dir}/${file}`, warnings });
                }

                // Passed checks - add to bucket
                seenIds.set(id, `${dir}/${file}`);
                if (!buckets.has(category)) buckets.set(category, []);

                // If --base-url is provided, rewrite the shader URL to absolute
                // x-meta is authoring/swarm provenance (see shader_definition.schema.json); the app never reads it.
                const { 'x-meta': _xMeta, ...outputDef } = shaderDef;
                if (BASE_URL && outputDef.url) {
                    const relativePath = outputDef.url.replace(/^\.?\//, '');
                    outputDef.url = `${BASE_URL}/${relativePath}`;
                }
                buckets.get(category).push(outputDef);

            } catch (e) {
                console.error(`Error parsing ${dir}/${file}:`, e);
            }
        });
    });

    // Write out each category file from buckets
    const activeCategories = new Set();
    buckets.forEach((list, category) => {
        activeCategories.add(`${category}.json`);
        const outputPath = path.join(OUTPUT_DIR, `${category}.json`);
        fs.writeFileSync(outputPath, JSON.stringify(list, null, 2));
        console.log(`Generated ${category}.json with ${list.length} shaders.`);
    });

    // Remove stale list files left over from renamed/legacy categories
    if (fs.existsSync(OUTPUT_DIR)) {
        const staleLists = fs.readdirSync(OUTPUT_DIR).filter((file) => {
            return file.endsWith('.json') && !activeCategories.has(file);
        });
        staleLists.forEach((file) => {
            fs.unlinkSync(path.join(OUTPUT_DIR, file));
            console.log(`Removed stale list file: ${file}`);
        });
    }

    // Summary Report
    console.log("\n--- Generation Summary ---");
    if (skippedMultipassSecondaries.length > 0) {
        console.log(`\nSKIPPED MULTIPASS SECONDARIES (${skippedMultipassSecondaries.length}):`);
        skippedMultipassSecondaries.forEach((s) => console.log(`  - ${s.id} (${s.file})`));
    }
    if (skippedDuplicates.length > 0) {
        console.log(`\nSKIPPED DUPLICATES (${skippedDuplicates.length}):`);
        skippedDuplicates.forEach(d => console.log(`  - ${d.id} (in ${d.file}, duplicate of ${d.original})`));
    }
    if (missingFiles.length > 0) {
        console.log(`\nSKIPPED MISSING FILES (${missingFiles.length}):`);
        missingFiles.forEach(f => console.log(`  - ${f.id} (wgsl: ${f.path})`));
    }
    if (invalidShaders.length > 0) {
        console.log(`\nSKIPPED INVALID SHADERS (${invalidShaders.length}):`);
        invalidShaders.forEach(s => console.log(`  - ${s.id} (${s.file}): ${s.reason}`));
    }
    if (warnShaders.length > 0) {
        console.log(`\nSHADERS WITH WARNINGS (${warnShaders.length}):`);
        warnShaders.forEach(s => s.warnings.forEach(w => console.log(`  - ${s.id} (${s.file}): ${w}`)));
    }
    console.log("\nDone.");

    try {
        const { execSync } = require('child_process');
        execSync('node scripts/generate-shader-id-aliases.mjs', { stdio: 'inherit' });
    } catch (e) {
        console.error('Failed to generate shader id aliases:', e.message);
        process.exit(1);
    }

    try {
        const { execSync } = require('child_process');
        execSync('node scripts/generate_shader_coordinates.mjs', { stdio: 'inherit' });
    } catch (e) {
        console.error('Failed to generate shader coordinates:', e.message);
        process.exit(1);
    }

} else {
    console.log("No shader_definitions directory found.");
}
