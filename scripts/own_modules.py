"""Keep each bridge's helper modules apart while their tests share one process.

Several bridges have a helper of the same name, such as cashel_job.py or
cashel_glb.py. An app only ever loads one bridge's helpers. The test runner
loads them all, so a test file takes its own copies here and has them put
back before its tests run.
"""
import sys


def forget():
    for name in [name for name in sys.modules if name.startswith("cashel_")]:
        del sys.modules[name]


class OwnModules:
    """Use as a context manager around a test file's imports of one bridge's helpers."""

    def __init__(self, folder):
        self.folder = str(folder)
        self.modules, self.path = {}, []

    def __enter__(self):
        forget()
        self.path = list(sys.path)
        sys.path.insert(0, self.folder)
        return self

    def __exit__(self, *_):
        self.modules = {name: module for name, module in sys.modules.items() if name.startswith("cashel_")}
        self.leave()

    def set_up(self):
        """The test file's setUpModule."""
        self.__enter__()
        sys.modules.update(self.modules)

    def leave(self):
        """The test file's tearDownModule."""
        forget()
        sys.path[:] = self.path
