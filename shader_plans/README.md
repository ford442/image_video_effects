# Shader Plan Queue System

> This folder's dated `YYYY-MM-DD_name.md` files are **new shader** briefs.
> Upgrading an existing catalog effect is a different job: add 2–4 native ideas
> to that file. Live contract: [`docs/SHADER_UPGRADE_BATCH.md`](../docs/SHADER_UPGRADE_BATCH.md).
> Category `*_upgrades.md` files in this folder are idea scouts for existing
> effects, not a completeness standard and not this new-shader FIFO queue.

Dated shader plan files to track pending, in-progress, and completed shader implementations.

## WGSL skeleton (plans and implementations)

Plans must **not** embed the 13 binding declarations or `struct Uniforms`: every
catalog shader gets them from the generated prelude, and CI rejects a pasted copy.
Start the implementation with `python3 scripts/new_shader.py "<Name>" --category <cat>`
or this skeleton:

```wgsl
// ═══════════════════════════════════════════════════════════════════
//  <Shader Name>
//  Category: <category>
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
  // ... write writeTexture, writeDepthTexture and dataTextureA ...
}
```

A plan that still contains a pasted header is migrated on implementation with
`python3 scripts/migrate_to_prelude.py --files public/shaders/<id>.wgsl`.

## File Naming Convention

```
shader_plans/
├── README.md                          # This file - system documentation
├── queue.json                         # Queue index - tracks status of all plans
├── 2026-03-05_hyper-labyrinth.md     # Completed plan (date prefix)
├── 2026-03-06_chronos-labyrinth.md   # Completed plan
├── 2026-03-07_celestial-forge.md     # Pending implementation
└── 2026-03-08_bioluminescent-abyss.md # Next in queue
```

## Workflow

### 1. Morning - Create Plan
Scheduled task creates: `shader_plans/YYYY-MM-DD_shader-name.md`

### 2. Daytime - Review
- Review the plan
- If approved → Update `queue.json` status to "approved"
- If rejected → Update status to "rejected", remove file

### 3. Evening - Implement
- **Claim first**, before writing code: `node scripts/queue.mjs claim --agent=<name> --branch=<branch>`
  takes the oldest available plan (or `claim <slug>` for a specific one), marks it
  `in_progress` and pushes that change to `main`. If another agent holds it, the claim is
  refused: pick another (`node scripts/queue.mjs list`). Claims older than 72 h are treated as
  abandoned; `node scripts/queue.mjs release <slug>` hands one back.
- Branch from fresh `main` (`git fetch origin main && git switch -c <branch> origin/main`) and
  implement that shader only: one shader per PR.
- Do **not** edit `queue.json` in the PR. After the PR merges,
  `.github/workflows/regenerate-generated-files.yml` marks the item `completed` once
  `shader_definitions/<category>/<shader_id>.json` exists on `main` (`shader_id` defaults to
  `gen-<slug>`; `claim --shader-id=<id>` overrides it).

## queue.json Structure

```json
{
  "current": "2026-03-07_celestial-forge",
  "queue": [
    {
      "id": "celestial-forge",
      "date": "2026-03-07",
      "file": "2026-03-07_celestial-forge.md",
      "status": "approved",
      "created_at": "2026-03-07T08:00:00Z"
    },
    {
      "id": "bioluminescent-abyss",
      "date": "2026-03-08",
      "file": "2026-03-08_bioluminescent-abyss.md",
      "status": "pending_review",
      "created_at": "2026-03-08T08:00:00Z"
    }
  ],
  "completed": [
    {
      "id": "chronos-labyrinth",
      "date": "2026-03-06",
      "file": "2026-03-06_chronos-labyrinth.md",
      "implemented": "2026-03-06T20:30:00Z",
      "shader_file": "gen-chronos-labyrinth.wgsl"
    }
  ],
  "rejected": []
}
```

## Status Values

- `pending_review` - Just created, needs review
- `approved` - Ready to implement
- `in_progress` - Claimed by an agent (`claimed_by`, `claimed_at`, `shader_id`, optional `claim_branch`)
- `completed` - Shader implemented and merged
- `rejected` - Won't be implemented
- `hold` - Paused, implement later

## Rules

0. **Claim before building** (above). CI checks that `queue.json` parses and has no duplicate
   open items (`node scripts/queue.mjs validate`).

1. **FIFO Order**: Implement oldest `approved` plan first
2. **No Skipping**: Can't implement plan N+1 before plan N is done
3. **Daily Limit**: Only create one plan per day
4. **No Overwrite**: Each plan gets its own dated file
5. **Clean Queue**: Remove rejected plans or move to archive/
