Set-Location backend
python -m pytest tests -q -p no:cacheprovider --tb=line -rA *> pytest_out.txt
Get-Content pytest_out.txt
