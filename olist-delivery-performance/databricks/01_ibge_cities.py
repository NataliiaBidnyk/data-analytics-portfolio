# Databricks notebook source
# MAGIC %pip install requests

# COMMAND ----------

import requests
from pyspark.sql import Row

# 1. Fetch the data
url = "https://servicodados.ibge.gov.br/api/v1/localidades/municipios"
response = requests.get(url)
municipios = response.json()

# 2. Pre-process the list (similar to your working Pandas approach)
# This avoids letting Spark guess the complex/nested schema
data_preprocessed = [
    Row(
        ibge_id=str(m["id"]),
        city_official=m["nome"],
        state=m["microrregiao"]["mesorregiao"]["UF"]["sigla"] if m.get("microrregiao") else None
    ) for m in municipios
]

# 3. Create DataFrame from the flat list
bronze_df = spark.createDataFrame(data_preprocessed)

# 4. Write to your existing bronze schema
target_table = "olist.olist_layers.bronze_ibge_municipios"

bronze_df.write \
    .format("delta") \
    .mode("overwrite") \
    .saveAsTable(target_table)

# 5. Display the result
display(spark.table(target_table).limit(10))