# Tests

Run host regression checks from the repo root:

```powershell
python -W error::ResourceWarning -m unittest discover -s tests -p "test_*.py"
```

The FAT32 reader checks cover nested file extraction, data integrity, memory use and releasing the disk image. The `tosz.py` checks expand stock TempleOS `.Z` files. GitHub Actions runs these on every push.

Planned test categories: tool tests on the host, emulator boot smoke tests,
filesystem image tests, compatibility tests and regression tests for fixed
issues.
