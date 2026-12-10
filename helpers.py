import pandas as pd

# For single-sheet Online Retail.xlsx:
df = pd.read_excel("./data/Online Retail.xlsx")

# print number of sheets
print(df.head())

# (Optional) If using Online Retail II with two tabs, combine them:
# sheets = pd.read_excel("online_retail_II.xlsx", sheet_name=None)
# df = pd.concat(sheets.values(), ignore_index=True)

df.to_csv("online_retail.csv", index=False)