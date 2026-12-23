# Retail Customer Analytics | 零售经营分析与客户价值挖掘

[中文解读](#中文解读) · [Power BI report (PDF, Chinese)](dashboard/Retail_Customer_Analytics.pdf) · [Model comparison (CSV)](results/kmeans_model_evaluation.csv) · [运行与核验](#运行与核验)

Which households account for most spending, and do sales stay higher after a promotion ends? I analysed **2,500 households**, approximately **2.6 million transaction lines** and **30 campaigns** from dunnhumby’s *The Complete Journey* to answer these questions.

## Key findings

| Business question | Finding | Suggested action |
| --- | --- | --- |
| Who should receive retention offers? | The 873 high-value loyal households represented **34.92%** of households and accounted for **68.60%** of spending over the last 365 days. | Test retention offers with high-value households whose purchase frequency is falling. Track repeat purchases and incremental gross profit. |
| Where are sales concentrated? | The grocery department accounted for **50.81%** of total sales. The top five departments together accounted for **84.39%**. | Monitor stockouts on bestsellers and review slower items against margins and inventory turnover. |
| Did sales gains last? | Across 6,477 assignments with complete observation windows, daily sales averaged **1.24% above** the 28-day baseline during campaigns and **1.33% below** it in the following 28 days. | Use a randomised holdout group to estimate the incremental effect of promotions. |
| How widely were coupons used? | **754 of 1,397** campaign–coupon pairs had no redemptions. Three campaigns accounted for **71.35%** of all 2,318 redemptions. | Check offer reach, eligible products and spending thresholds before changing the coupon mix. |

## How I checked the results

- **Sales reconciliation.** I used [MySQL 8](sql/sales_reconciliation.sql) to compare sales totals from individual transaction lines and shopping baskets. Both came to **8,057,463.08**.
- **Customer segmentation.** I compared [27 K-means configurations](notebooks/02_RFM_Analysis.ipynb) in Python with scikit-learn using recency, frequency and monetary value (RFM). The selected four-cluster model had a mean adjusted Rand index of **0.9991** across five random seeds. Two additional groups covered inactive households and those with limited purchase history.
- **Campaign overlap.** After [excluding overlapping campaigns](notebooks/04_Campaign_Performance_Analysis.ipynb) across the full observation window, the pattern persisted for 2,122 assignments (+1.02% during, −1.76% after). Seasonality and targeting could also explain these changes.

Run `python scripts/check_results.py` from the repository root with Python 3.11 to validate the published model comparison. The full analysis requires the source data. The [DAX checks](dax/) require the original Power BI model. Neither is included here.

## 中文解读

基于 dunnhumby *The Complete Journey* 的 2,500 户家庭、约 260 万条商品交易明细和 30 场营销活动，分析哪些客户贡献了主要销售额，以及营销活动结束后消费能否持续。

[查看六页 Power BI 报告](dashboard/Retail_Customer_Analytics.pdf) · [比较 27 组聚类结果](results/kmeans_model_evaluation.csv) · [查看营销分析代码](notebooks/04_Campaign_Performance_Analysis.ipynb)

[![经营总览，包含周度销售趋势、客群贡献和活动响应率](dashboard/overview.png)](dashboard/Retail_Customer_Analytics.pdf)

### 哪些客户值得优先维护？

近 365 天，873 户高价值忠诚家庭占全部家庭的 **34.92%**，贡献同期消费金额的 **68.60%**。在营销覆盖的家庭中，这一客群的响应率为 38.06%，比整体高 10.66 个百分点。建议先对购买频次下降的高价值家庭测试留存方案，跟踪复购率及增量毛利。

以第 711 天为基准，使用最近一次购买距今天数、近 365 天购买频次和消费金额构建 RFM 特征。对 2,476 户家庭比较三种预处理方案和 K=2–10，每组使用五个随机种子。综合簇规模、轮廓系数和稳定性，选择对数变换、标准化及加权后的 K=4 方案。其平均调整兰德指数（ARI）为 0.9991，反映不同随机种子下的一致性。另将 365 天未消费、观察期过短的家庭单独分组，最终得到六类客群。

### 哪些商品部门贡献了主要销售额？

GROCERY 部门贡献了全部销售额的 **50.81%**，前五大部门合计贡献 **84.39%**。建议优先监测核心部门畅销商品的缺货情况，同时结合毛利和库存周转评估长尾商品。

### 活动期间的增长能否延续？

7,208 条家庭与活动的分配记录中，6,477 条具备完整观察窗口。以活动前 28 天为基准，比较活动期间和结束后 28 天的日均销售额。

| 样本范围 | 分配记录数 | 活动期间相对活动前 | 活动后相对活动前 |
|---|---:|---:|---:|
| 完整观察窗口 | 6,477 | +1.24% | −1.33% |
| 活动期间无重叠 | 2,928 | +0.57% | −2.03% |
| 全观察期无重叠 | 2,122 | +1.02% | −1.76% |

三种口径下，活动后的日均销售额均低于活动前。样本构成、季节性和活动定向都可能影响结果。建议设置随机留出组，评估活动带来的增量销售及促销成本。

### 优惠券核销集中在哪里？

1,135 个不同券码在各场活动中形成 1,397 项“活动 × 券码”配置。643 项至少核销一次，利用率为 **46.03%**。活动 18、13、8 合计贡献 1,654 条核销记录，占全部 2,318 条的 **71.35%**。配置利用率衡量使用覆盖面，核销次数允许同一配置重复计数。建议结合投放规模、商品适用范围和使用门槛排查未核销配置。

## 运行与核验

仅需 Python 3.11 即可在仓库根目录核验公开的汇总表，无需安装第三方库。脚本检查配置组合、指标有效性及选定配置的 ARI，不会重新训练模型。

```bash
python scripts/check_results.py
```

### 分析流程与输入

此仓库提供公开展示版。交易明细、家庭级数据、模型文件和含内嵌数据的 PBIX 未收录。完整分析依赖本地加工表。使用有权访问的数据，并将下列 CSV 放在本地 `data/processed/` 下。建议使用 Python 3.11，运行 `python -m pip install -r requirements.txt` 后从项目根目录启动 JupyterLab。依赖文件列出建议范围，未锁定原环境版本。

先将原始 CSV 放入 `data/raw/`，运行 [01 数据检查](notebooks/01_Data_Inspection.ipynb)。在空的独立 MySQL 8 实例中，按编号执行 [01–12 脚本](sql/)，使用同一会话。先用 01 查看 `secure_file_priv`，将 03 中的 `/path/to/mysql-uploads/` 全部替换为数据库服务器允许的导入目录，并将八份 CSV 放入该目录。03 会追加数据，06 会添加主键和索引，07 和 12 会创建表或视图，请勿在已有项目库上重复执行。

将以下查询结果导出为带表头的 UTF-8 CSV，保留券码和标识符的完整精度。营销数据对应 [12_campaign_analysis.sql](sql/12_campaign_analysis.sql) 末尾的 Step 27.8.5.2 至 27.8.5.7。

| 来源 | data/processed/ 下的文件名 |
|---|---|
| 11 · SELECT * FROM dws_household_rfm（全部行） | household_rfm.csv |
| 12 · dim_campaign | campaign_dimension.csv |
| 12 · dwd_coupon_product | coupon_product_mapping.csv |
| 12 · dim_campaign_coupon | campaign_coupon_dimension.csv |
| 12 · dwd_redemption_basket_evidence | redemption_basket_evidence.csv |
| 12 · dwd_coupon_redemption | coupon_redemption_fact.csv |
| 12 · dws_household_campaign | household_campaign_analysis.csv |

1. [RFM 与模型比较](notebooks/02_RFM_Analysis.ipynb) 读取 household_rfm.csv，生成预处理结果、候选模型和分群标签。
2. [客户画像](notebooks/03_Customer_Segmentation.ipynb) 读取上一步生成的标签与本地模型，输出 household_final_segmentation.csv。仅加载自己生成的 joblib 文件。
3. [营销活动分析](notebooks/04_Campaign_Performance_Analysis.ipynb) 还需 campaign_dimension.csv、coupon_product_mapping.csv、campaign_coupon_dimension.csv、redemption_basket_evidence.csv、coupon_redemption_fact.csv 和 household_campaign_analysis.csv。
4. [销售核对 SQL](sql/sales_reconciliation.sql) 在已有 MySQL 分层表上分别汇总交易明细与购物篮。原项目两端销售额均为 8,057,463.08。
5. [销售导出脚本](scripts/export_powerbi_sales.py) 依赖本地 retail_analytics 数据库中的 dwd_product、ads_weekly_performance、dws_basket、dwd_transaction 及第 2 步的家庭分群结果。在根目录运行 `python scripts/export_powerbi_sales.py`，按提示输入连接信息。
6. [DAX 验证查询](dax/) 依赖原 Power BI 语义模型中的度量值，供查看核验方法。静态 PDF 只显示表格可见行，总计覆盖当前筛选范围内的全部记录。
