# bf19_e-x_design

## Python RTL karsilastirma

`bf19_rtl_compare.py`, verilen girdileri BF19 formatina cevirir, Python `math.exp`
referans sonucunu BF19'a yuvarlar, `bf19_exp` RTL'ini Vivado xsim ile calistirir
ve RTL/reference cikislari icin ULP farkini raporlar.

Ornekler:

```powershell
python .\bf19_rtl_compare.py
python .\bf19_rtl_compare.py --values 0 1 -1 0.5 88 100 -100
python .\bf19_rtl_compare.py --random 100 --min -10 --max 10 --seed 1
python .\bf19_rtl_compare.py --random 1000 --max-ulp 12
```
