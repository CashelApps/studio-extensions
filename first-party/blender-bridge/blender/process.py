# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Run one fixed job on the isolated copy of each requested model."""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
import cashel_job as job  # noqa: E402
import cashel_models as models  # noqa: E402
import cashel_operators as operators  # noqa: E402


def main():
    folder = job.job_folder()
    try:
        tools = (*models.JOBS, "blender_operators", "run_blender_operator")
        handoff = job.read_job(folder, tools)
        tool, args = handoff["tool"], handoff["arguments"]
        if tool == "blender_operators":
            job.say(folder, says=operators.describe(args))
            return
        action = operators.run if tool == "run_blender_operator" else models.JOBS[tool]
        results = []
        for entry in handoff["objects"]:
            result = models.process(folder, entry, action, args)
            results.append((entry["asset"], result))
        job.say(folder, says=job.batch_summary(results))
    except Exception as error:
        message = str(error) if isinstance(error, job.Problem) else (
            "Blender could not finish this job. Check the models and try one at a time."
        )
        job.say(folder, problem=message)
        raise RuntimeError(message) from None


if __name__ == "__main__":
    main()
