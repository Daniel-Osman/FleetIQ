# Portfolio Project Idea

> Exported: 2026-11-19T21:09:23.706Z
> Source: https://chatgpt.com/c/6aff5aa2-ca18-83ed-b128-97a128e18cd9

## User1

Give me a project portfolio idea that I can put on my portfolio to show that I am capable of managing data, understand it, and visualize it, Make decision based on it and more, I want this project to impress big companies that have a lot of data.

main tools i want to use:
Google Data Studio, Google BigQuery

---

## Assistant2

I’ll focus on one portfolio project that demonstrates large-scale data engineering, analytics, visualization, and measurable business decisions—not just a dashboard. I’ll also check which public datasets and BigQuery features make it practical to build.

---

## Assistant3

# Portfolio Project: FleetIQ — Enterprise Data Intelligence Platform

<box gap={2}>
  <row align="center" gap={2} wrap="wrap">
    <badge color="success">My top recommendation</badge>
    <badge color="secondary">Advanced portfolio project</badge>
  </row>
  <title size="xl">Turn 100 million+ records into business decisions</title>
</box>

Build an enterprise-grade analytics platform that processes massive transportation datasets, identifies business opportunities, predicts demand, and recommends operational decisions using **Google BigQuery and Google Data Studio**.

This project would be designed to demonstrate skills relevant to data-heavy companies such as Uber, Amazon, Google, and large logistics or e-commerce businesses.

The key difference between this project and a typical analytics portfolio project is that **you won't just present charts. You'll build a complete system that moves from raw data to an actionable business recommendation.**

## 1. The business problem

Imagine you're a data analyst working for a large mobility company operating thousands of vehicles across New York City.

Management needs answers to questions such as:

- Which locations and hours generate the highest trip volumes?
- How does demand change by season, weekday, and location?
- Where are the biggest operational opportunities?
- Can we predict tomorrow's demand using historical patterns?
- If we have a limited number of vehicles, where should we position them?
- What is the expected financial impact of changing our operations?

FleetIQ would investigate those questions using real historical transportation records.

## 2. Why this dataset?

Use the publicly available <Link url="https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page" title="NYC Taxi and Limousine Commission trip records"/>.

The data includes pickup and drop-off times, geographic zones, distances, and fare information. NYC publishes monthly Parquet files, and Google also provides historical taxi datasets in BigQuery. <Cite refs={["turn403621search1","turn205942search19","turn533522search31"]}/>

<box gap={2}>
  <grid columns={3} gap={2}>
    <grid-item>
      <box background="surface-secondary" radius="lg" padding={3} gap={1}>
        <icon name="database" color="secondary" size="lg"/>
        <title size="xl" color="default">100M+</title>
        <caption>Target records to process</caption>
      </box>
    </grid-item>
    <grid-item>
      <box background="surface-secondary" radius="lg" padding={3} gap={1}>
        <icon name="layers" color="secondary" size="lg"/>
        <title size="xl" color="default">3</title>
        <caption>Data warehouse layers</caption>
      </box>
    </grid-item>
    <grid-item>
      <box background="surface-secondary" radius="lg" padding={3} gap={1}>
        <icon name="chart-no-axes-combined" color="secondary" size="lg"/>
        <title size="xl" color="default">5</title>
        <caption>Analytics dashboards</caption>
      </box>
    </grid-item>
  </grid>
  <caption>These are proposed project scope targets, not results already achieved.</caption>
</box>

By working with a large historical dataset rather than a small CSV, you'll demonstrate how to build systems that handle genuine data volume, imperfect records, changing schemas, and expensive analytical queries.

And because the source data is public, your work can be reproduced and independently checked by recruiters.

## 3. Technical architecture

Your two primary tools remain Google BigQuery and Google Data Studio. The supporting tools make the project production-oriented.

<box border radius="xl" padding={3} gap={2}>
  <box background="surface-secondary" radius="md" padding={3} align="center" gap={1}>
    **Data sources**

    <text size="xs" color="secondary" textAlign="center">NYC taxi records · Taxi zones · Historical weather (optional)</text>
  </box>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <box border radius="md" padding={3} align="center" gap={1}>
    **Python + Google Cloud Storage**

    <text color="secondary" size="xs" textAlign="center">Ingestion · Batch processing · Source validation</text>
  </box>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <box background="rgba(66,133,244,0.07)" border={{size:1,color:"rgba(66,133,244,0.25)"}} radius="md" padding={3} align="center" gap={1}>
    **Google BigQuery**

    <grid columns={3} gap={1}>
      {#each [{name:"Bronze",desc:"Raw data"},{name:"Silver",desc:"Clean data"},{name:"Gold",desc:"Business metrics"}] as layer}
        <grid-item>
          <box background="surface" radius="sm" padding={2} align="center" gap={1}>
            <text weight="medium" size="sm">{layer.name}</text>
            <caption>{layer.desc}</caption>
          </box>
        </grid-item>
      {/each}
    </grid>
  </box>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <grid columns={2} gap={2}>
    <grid-item>
      <box border radius="md" padding={3} align="center" gap={1}>
        **BigQuery ML**

        <caption textAlign="center">Forecasting, anomalies</caption>
      </box>
    </grid-item>
    <grid-item>
      <box border radius="md" padding={3} align="center" gap={1}>
        **Decision Engine**

        <caption textAlign="center">Scenarios, recommendations</caption>
      </box>
    </grid-item>
  </grid>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <box background="surface-secondary" radius="md" padding={3} align="center" gap={1}>
    **Google Data Studio**

    <text size="xs" color="secondary" textAlign="center">Executive dashboards · Geographic insights · Decision support</text>
  </box>
</box>

<caption>Google Data Studio is the current name of the product formerly known as Looker Studio; Google restored the Data Studio name in April 2026. <Cite refs={["turn205942search0"]}/></caption>

### Recommended technology stack

| Tool | Responsibility |
|---|---|
| **Google BigQuery** | Data warehouse, advanced SQL, analytical computations |
| **Google Data Studio** | Business intelligence, interactive reporting |
| Google Cloud Storage | Raw files and ingestion staging |
| Python + Pandas/Polars | Ingestion, validation, exploratory analysis |
| Google Dataform | SQL transformations, dependencies, testing |
| BigQuery ML | Demand forecasting and anomaly detection |
| GitHub + GitHub Actions | Version control, automated checks, documentation |

Google Dataform is a particularly useful addition because it supports dependency-aware SQL workflows and data quality assertions within BigQuery. <Cite refs={["turn533522search3","turn533522search18"]}/>

## 4. Build five dashboards

Each dashboard should serve a different decision-maker, rather than simply display the same data in different charts.

<box gap={3}>
  <row align="start" gap={3}>
    <AsyncImage query="modern enterprise transportation business intelligence dashboard light mode KPI cards revenue trend area chart clean SaaS analytics interface" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **01 — Executive Command Center**

      Present total completed trips, gross fare volume, growth trends, seasonality, and significant changes.

      *Decision:* Which markets or time periods deserve management attention?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="NYC Manhattan Brooklyn geographic geospatial analytic dashboard heatmap ride demand map blue orange density data visualization" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **02 — Geographic Demand Intelligence**

      Map trips by pickup zone, hour, borough, and weekday using BigQuery GIS and Data Studio geographic charts.

      *Decision:* Which zones have the strongest observed pickup activity?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="professional analytics forecasting dashboard actual versus forecast line chart confidence intervals timeseries forecasting anomaly detection clean interface" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **03 — Predictive Demand Analytics**

      Forecast trip volume, compare predictions against actual demand, highlight unusual changes, and show forecast uncertainty.

      *Decision:* What demand patterns should operations prepare for?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="business operations analytics dashboard what-if scenario optimization resource allocation sliders budget expected revenue waterfall chart professional UI" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **04 — Decision Simulation Lab**

      Let executives adjust hypothetical available vehicles, operating budget, time window, and allocation rules. Calculate modeled outcomes and trade-offs.

      *Decision:* Which allocation scenario performs best under stated assumptions?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="cloud data observability analytics dashboard data quality metrics pipeline freshness latency cost query bytes scanned status charts enterprise design" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **05 — Data Reliability & Cost Observatory**

      Monitor data freshness, invalid records, pipeline failures, query performance, and BigQuery spending.

      *Decision:* Can the company trust its numbers, and is the analytics platform cost-efficient?
    </box>
  </row>
</box>

<caption>These are visual design references, not actual FleetIQ dashboards or computed results.</caption>

Data Studio supports connecting directly to BigQuery and using parameters in custom SQL queries, which makes the interactive scenario dashboard feasible without building an entirely separate frontend. <Cite refs={["turn139367search0","turn139367search13"]}/>

## 5. The feature that makes this project stand out

**Build a decision engine, not just a reporting engine.**

Example: a fictional mobility operator has 200 vehicles available for the next shift. FleetIQ uses historical demand, forecasts, geographic constraints, and user-defined assumptions to recommend a distribution.

{@body const [fleet,setFleet] = DIL.useState(200)}
{@body const [target,setTarget] = DIL.useState("balanced")}
{@body const weights = target==="volume"?[35,30,15,12,8]:target==="yield"?[40,22,15,15,8]:[30,25,20,15,10]}
{@body const names = ["Midtown","Upper East Side","Downtown","Brooklyn","Other zones"]}
{@body const nums = weights.map(w=>Math.floor(fleet*w/100))}
{@body const remainder = fleet-nums.reduce((a,b)=>a+b,0)}
{@body const allocations = nums.map((v,i)=>v+(i===0?remainder:0))}
<box border radius="xl" padding={3} gap={3}>
  <row justify="between" align="center">
    <box gap={1}>
      <title size="lg">Fleet allocation simulator</title>
      <caption>Illustrative interface · Hypothetical allocations</caption>
    </box>
    <icon name="sliders-horizontal" color="secondary" size="lg"/>
  </row>
  <box gap={1}>
    <row justify="between" align="center">
      <label>Available vehicles</label>
      <title size="lg" tabularNums>{fleet}</title>
    </row>
    <slider min={50} max={1000} step={25} value={fleet} onChange={setFleet}/>
  </box>
  <box gap={1}>
    <label>Allocation strategy</label>
    <radio-group direction="col" value={target} onChange={setTarget}>
      <radio value="balanced">Balanced allocation</radio>
      <radio value="volume">Prioritize trip volume</radio>
      <radio value="yield">Prioritize higher fare opportunities</radio>
    </radio-group>
  </box>
  <box gap={2}>
    {#each names as name,i}
      <box gap={1} key={name}>
        <row align="center" justify="between">
          <text size="sm">{name}</text>
          <text size="sm" weight="medium" tabularNums>{allocations[i]} vehicles</text>
        </row>
        <box background="surface-tertiary" radius="full" height="9px" clip>
          <box background="rgba(55,115,194,0.8)" width={`${weights[i]}%`} height="100%" radius="full"/>
        </box>
      </box>
    {/each}
  </box>
  <row justify="between" align="center">
    <text color="secondary" weight="medium" size="sm">Allocated vehicles</text>
    <text weight="medium" tabularNums>{allocations.reduce((a,b)=>a+b,0)} / {fleet}</text>
  </row>
  <button block color="primary" onClick={()=>GenUI.copy(`FleetIQ illustrative scenario\nFleet size: ${fleet}\nStrategy: ${target}\n${names.map((n,i)=>`${n}: ${allocations[i]} vehicles`).join("\n")}\nNote: illustrative, not data-driven recommendations.`)}>
    <icon name="copy" size="sm"/> Copy example scenario
  </button>
  <caption>The allocations above are demonstration percentages, not outputs of an actual trained or optimized model. The finished project should replace them with evaluated model results.</caption>
</box>

To make the real engine credible, compare recommended allocations against a baseline (such as allocation proportional to the previous week's trip volume). Backtest decisions on unseen historical periods and report uncertainty, forecast error, and modeled improvement.

A crucial limitation: **completed taxi trips are not equal to total customer demand.** Trip records alone do not show every unfulfilled request, idle vehicle, or operating cost. Therefore, you must describe dispatch recommendations as simulations rather than proven profit improvements. Demonstrating that you understand such limitations is itself an important analytical skill.

## 6. What you must prove technically

| Capability | Concrete proof for recruiters |
|---|---|
| Data engineering | Repeatable ingestion and incremental updates |
| Data modeling | Documented fact and dimension tables |
| SQL proficiency | Window functions, joins, CTEs, aggregations, geospatial queries |
| Data quality | Automated tests, rejected-record tracking, schema drift detection |
| Scale | Workload tested at 100M+ records |
| Optimization | Before/after query costs, bytes scanned, and runtime |
| Predictive analytics | Forecast accuracy against a simple baseline |
| Visualization | Five usable, interactive Data Studio dashboards |
| Business intelligence | Written recommendations connected to measurable KPIs |
| Governance | IAM, lineage, data dictionary, reproducible pipelines |

The most impressive technical demonstration could be comparing identical queries against unoptimized and optimized BigQuery tables.

Use partitioning, clustering, and preaggregated reporting tables, then measure their impact. These are documented BigQuery approaches to reducing unnecessary data scans. <Cite refs={["turn403621search3","turn403621search12"]}/>

## 7. Implementation roadmap

<box gap={2}>
  <list marker="number" connector="solid" gap={3}>
    <list-item>
      **Milestone 1 — Establish the data foundation**

      Start with 3–6 months of data. Build ingestion, validate records, document schemas, and design BigQuery Bronze/Silver/Gold layers.

      <caption>Deliverable: reproducible data pipeline and initial warehouse.</caption>
    </list-item>
    <list-item>
      **Milestone 2 — Build the analytical model**

      Create daily/hourly KPI marts, geographic dimensions, SQL tests, and initial executive dashboards.

      <caption>Deliverable: trustworthy, documented business metrics.</caption>
    </list-item>
    <list-item>
      **Milestone 3 — Demonstrate scale**

      Expand to multiple years and target 100M+ records. Benchmark partitioning, clustering, and reporting queries.

      <caption>Deliverable: performance and cost optimization report.</caption>
    </list-item>
    <list-item>
      **Milestone 4 — Develop predictive intelligence**

      Train demand forecasting models using BigQuery ML. Compare accuracy with seasonal-naive forecasting and validate using historical holdout periods.

      <caption>Deliverable: forecast dashboard, accuracy results, and model limitations.</caption>
    </list-item>
    <list-item>
      **Milestone 5 — Deliver decision intelligence**

      Build the allocation simulator, backtest recommendations, and publish an executive decision report.

      <caption>Deliverable: complete case study with defensible business recommendations.</caption>
    </list-item>
  </list>
</box>

## 8. What to publish on your portfolio

Your final portfolio entry should contain four things: a live interactive Data Studio report, a public GitHub repository with documented SQL and pipeline code, a technical architecture/cost-performance report, and a business case study showing the decisions supported by the data.

The case study should lead with a measurable business question, explain the data and assumptions, show the analysis, and finish with a recommendation supported by evidence. Avoid presenting hypothetical business improvements as actual savings.

### Project costs

BigQuery currently offers a monthly free tier covering the first 1 TiB of on-demand query processing and 10 GiB of storage. Additional usage, storage, and some ML or supporting cloud services may incur charges. Data Studio's BigQuery connection requires a Cloud billing project. <Cite refs={["turn403621search25","turn403621search0","turn139367search13"]}/>

Start with a limited historical range and set query byte limits, billing budgets, and spending alerts before scaling.

---

## Final assessment

<box gap={2}>
  <grid columns={2} gap={3}>
    {#each [{label:"Enterprise relevance",score:5},{label:"Data engineering depth",score:5},{label:"Business decision-making",score:5},{label:"Visual storytelling",score:5}] as metric}
      <grid-item>
        <box gap={1}>
          <text weight="medium" size="sm">{metric.label}</text>
          <row gap="3px">
            {#each [1,2,3,4,5] as n}
              <icon name="star" size="sm" color={n<=metric.score?"default":"tertiary"} />
            {/each}
          </row>
        </box>
      </grid-item>
    {/each}
  </grid>
  <caption>My assessment of the proposed project scope, assuming all milestones are completed successfully.</caption>
</box>

I would prioritize FleetIQ over a typical sales, HR, or e-commerce dashboard for your portfolio because it provides a convincing combination of **real-world data scale, geographic analysis, SQL engineering, predictive modeling, operational decision-making, and business communication**.

It's the difference between showing a company that you know how to use BigQuery and Data Studio, and showing that you can take responsibility for an analytics system that supports important business decisions.

---

## Assistant4

## 3. Technical architecture

Your two primary tools remain Google BigQuery and Google Data Studio. The supporting tools make the project production-oriented.

<box border radius="xl" padding={3} gap={2}>
  <box background="surface-secondary" radius="md" padding={3} align="center" gap={1}>
    **Data sources**

    <text size="xs" color="secondary" textAlign="center">NYC taxi records · Taxi zones · Historical weather (optional)</text>
  </box>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <box border radius="md" padding={3} align="center" gap={1}>
    **Python + Google Cloud Storage**

    <text color="secondary" size="xs" textAlign="center">Ingestion · Batch processing · Source validation</text>
  </box>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <box background="rgba(66,133,244,0.07)" border={{size:1,color:"rgba(66,133,244,0.25)"}} radius="md" padding={3} align="center" gap={1}>
    **Google BigQuery**

    <grid columns={3} gap={1}>
      {#each [{name:"Bronze",desc:"Raw data"},{name:"Silver",desc:"Clean data"},{name:"Gold",desc:"Business metrics"}] as layer}
        <grid-item>
          <box background="surface" radius="sm" padding={2} align="center" gap={1}>
            <text weight="medium" size="sm">{layer.name}</text>
            <caption>{layer.desc}</caption>
          </box>
        </grid-item>
      {/each}
    </grid>
  </box>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <grid columns={2} gap={2}>
    <grid-item>
      <box border radius="md" padding={3} align="center" gap={1}>
        **BigQuery ML**

        <caption textAlign="center">Forecasting, anomalies</caption>
      </box>
    </grid-item>
    <grid-item>
      <box border radius="md" padding={3} align="center" gap={1}>
        **Decision Engine**

        <caption textAlign="center">Scenarios, recommendations</caption>
      </box>
    </grid-item>
  </grid>
  <row justify="center">
    <icon name="arrow-down" color="tertiary" size="lg"/>
  </row>
  <box background="surface-secondary" radius="md" padding={3} align="center" gap={1}>
    **Google Data Studio**

    <text size="xs" color="secondary" textAlign="center">Executive dashboards · Geographic insights · Decision support</text>
  </box>
</box>

<caption>Google Data Studio is the current name of the product formerly known as Looker Studio; Google restored the Data Studio name in April 2026. <Cite refs={["turn205942search0"]}/></caption>

### Recommended technology stack

| Tool | Responsibility |
|---|---|
| **Google BigQuery** | Data warehouse, advanced SQL, analytical computations |
| **Google Data Studio** | Business intelligence, interactive reporting |
| Google Cloud Storage | Raw files and ingestion staging |
| Python + Pandas/Polars | Ingestion, validation, exploratory analysis |
| Google Dataform | SQL transformations, dependencies, testing |
| BigQuery ML | Demand forecasting and anomaly detection |
| GitHub + GitHub Actions | Version control, automated checks, documentation |

Google Dataform is a particularly useful addition because it supports dependency-aware SQL workflows and data quality assertions within BigQuery. <Cite refs={["turn533522search3","turn533522search18"]}/>

## 4. Build five dashboards

Each dashboard should serve a different decision-maker, rather than simply display the same data in different charts.

<box gap={3}>
  <row align="start" gap={3}>
    <AsyncImage query="modern enterprise transportation business intelligence dashboard light mode KPI cards revenue trend area chart clean SaaS analytics interface" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **01 — Executive Command Center**

      Present total completed trips, gross fare volume, growth trends, seasonality, and significant changes.

      *Decision:* Which markets or time periods deserve management attention?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="NYC Manhattan Brooklyn geographic geospatial analytic dashboard heatmap ride demand map blue orange density data visualization" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **02 — Geographic Demand Intelligence**

      Map trips by pickup zone, hour, borough, and weekday using BigQuery GIS and Data Studio geographic charts.

      *Decision:* Which zones have the strongest observed pickup activity?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="professional analytics forecasting dashboard actual versus forecast line chart confidence intervals timeseries forecasting anomaly detection clean interface" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **03 — Predictive Demand Analytics**

      Forecast trip volume, compare predictions against actual demand, highlight unusual changes, and show forecast uncertainty.

      *Decision:* What demand patterns should operations prepare for?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="business operations analytics dashboard what-if scenario optimization resource allocation sliders budget expected revenue waterfall chart professional UI" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **04 — Decision Simulation Lab**

      Let executives adjust hypothetical available vehicles, operating budget, time window, and allocation rules. Calculate modeled outcomes and trade-offs.

      *Decision:* Which allocation scenario performs best under stated assumptions?
    </box>
  </row>
  <divider color="subtle"/>
  <row align="start" gap={3}>
    <AsyncImage query="cloud data observability analytics dashboard data quality metrics pipeline freshness latency cost query bytes scanned status charts enterprise design" aspectRatio="4:3" maxWidth="144px"/>
    <box flex="1" gap={1}>
      **05 — Data Reliability & Cost Observatory**

      Monitor data freshness, invalid records, pipeline failures, query performance, and BigQuery spending.

      *Decision:* Can the company trust its numbers, and is the analytics platform cost-efficient?
    </box>
  </row>
</box>

<caption>These are visual design references, not actual FleetIQ dashboards or computed results.</caption>

Data Studio supports connecting directly to BigQuery and using parameters in custom SQL queries, which makes the interactive scenario dashboard feasible without building an entirely separate frontend. <Cite refs={["turn139367search0","turn139367search13"]}/>

## 5. The feature that makes this project stand out

**Build a decision engine, not just a reporting engine.**

Example: a fictional mobility operator has 200 vehicles available for the next shift. FleetIQ uses historical demand, forecasts, geographic constraints, and user-defined assumptions to recommend a distribution.

{@body const [fleet,setFleet] = DIL.useState(200)}
{@body const [target,setTarget] = DIL.useState("balanced")}
{@body const weights = target==="volume"?[35,30,15,12,8]:target==="yield"?[40,22,15,15,8]:[30,25,20,15,10]}
{@body const names = ["Midtown","Upper East Side","Downtown","Brooklyn","Other zones"]}
{@body const nums = weights.map(w=>Math.floor(fleet*w/100))}
{@body const remainder = fleet-nums.reduce((a,b)=>a+b,0)}
{@body const allocations = nums.map((v,i)=>v+(i===0?remainder:0))}
<box border radius="xl" padding={3} gap={3}>
  <row justify="between" align="center">
    <box gap={1}>
      <title size="lg">Fleet allocation simulator</title>
      <caption>Illustrative interface · Hypothetical allocations</caption>
    </box>
    <icon name="sliders-horizontal" color="secondary" size="lg"/>
  </row>
  <box gap={1}>
    <row justify="between" align="center">
      <label>Available vehicles</label>
      <title size="lg" tabularNums>{fleet}</title>
    </row>
    <slider min={50} max={1000} step={25} value={fleet} onChange={setFleet}/>
  </box>
  <box gap={1}>
    <label>Allocation strategy</label>
    <radio-group direction="col" value={target} onChange={setTarget}>
      <radio value="balanced">Balanced allocation</radio>
      <radio value="volume">Prioritize trip volume</radio>
      <radio value="yield">Prioritize higher fare opportunities</radio>
    </radio-group>
  </box>
  <box gap={2}>
    {#each names as name,i}
      <box gap={1} key={name}>
        <row align="center" justify="between">
          <text size="sm">{name}</text>
          <text size="sm" weight="medium" tabularNums>{allocations[i]} vehicles</text>
        </row>
        <box background="surface-tertiary" radius="full" height="9px" clip>
          <box background="rgba(55,115,194,0.8)" width={`${weights[i]}%`} height="100%" radius="full"/>
        </box>
      </box>
    {/each}
  </box>
  <row justify="between" align="center">
    <text color="secondary" weight="medium" size="sm">Allocated vehicles</text>
    <text weight="medium" tabularNums>{allocations.reduce((a,b)=>a+b,0)} / {fleet}</text>
  </row>
  <button block color="primary" onClick={()=>GenUI.copy(`FleetIQ illustrative scenario\nFleet size: ${fleet}\nStrategy: ${target}\n${names.map((n,i)=>`${n}: ${allocations[i]} vehicles`).join("\n")}\nNote: illustrative, not data-driven recommendations.`)}>
    <icon name="copy" size="sm"/> Copy example scenario
  </button>
  <caption>The allocations above are demonstration percentages, not outputs of an actual trained or optimized model. The finished project should replace them with evaluated model results.</caption>
</box>

To make the real engine credible, compare recommended allocations against a baseline (such as allocation proportional to the previous week's trip volume). Backtest decisions on unseen historical periods and report uncertainty, forecast error, and modeled improvement.

A crucial limitation: **completed taxi trips are not equal to total customer demand.** Trip records alone do not show every unfulfilled request, idle vehicle, or operating cost. Therefore, you must describe dispatch recommendations as simulations rather than proven profit improvements. Demonstrating that you understand such limitations is itself an important analytical skill.

## 6. What you must prove technically

| Capability | Concrete proof for recruiters |
|---|---|
| Data engineering | Repeatable ingestion and incremental updates |
| Data modeling | Documented fact and dimension tables |
| SQL proficiency | Window functions, joins, CTEs, aggregations, geospatial queries |
| Data quality | Automated tests, rejected-record tracking, schema drift detection |
| Scale | Workload tested at 100M+ records |
| Optimization | Before/after query costs, bytes scanned, and runtime |
| Predictive analytics | Forecast accuracy against a simple baseline |
| Visualization | Five usable, interactive Data Studio dashboards |
| Business intelligence | Written recommendations connected to measurable KPIs |
| Governance | IAM, lineage, data dictionary, reproducible pipelines |

The most impressive technical demonstration could be comparing identical queries against unoptimized and optimized BigQuery tables.

Use partitioning, clustering, and preaggregated reporting tables, then measure their impact. These are documented BigQuery approaches to reducing unnecessary data scans. <Cite refs={["turn403621search3","turn403621search12"]}/>

## 7. Implementation roadmap

<box gap={2}>
  <list marker="number" connector="solid" gap={3}>
    <list-item>
      **Milestone 1 — Establish the data foundation**

      Start with 3–6 months of data. Build ingestion, validate records, document schemas, and design BigQuery Bronze/Silver/Gold layers.

      <caption>Deliverable: reproducible data pipeline and initial warehouse.</caption>
    </list-item>
    <list-item>
      **Milestone 2 — Build the analytical model**

      Create daily/hourly KPI marts, geographic dimensions, SQL tests, and initial executive dashboards.

      <caption>Deliverable: trustworthy, documented business metrics.</caption>
    </list-item>
    <list-item>
      **Milestone 3 — Demonstrate scale**

      Expand to multiple years and target 100M+ records. Benchmark partitioning, clustering, and reporting queries.

      <caption>Deliverable: performance and cost optimization report.</caption>
    </list-item>
    <list-item>
      **Milestone 4 — Develop predictive intelligence**

      Train demand forecasting models using BigQuery ML. Compare accuracy with seasonal-naive forecasting and validate using historical holdout periods.

      <caption>Deliverable: forecast dashboard, accuracy results, and model limitations.</caption>
    </list-item>
    <list-item>
      **Milestone 5 — Deliver decision intelligence**

      Build the allocation simulator, backtest recommendations, and publish an executive decision report.

      <caption>Deliverable: complete case study with defensible business recommendations.</caption>
    </list-item>
  </list>
</box>

## 8. What to publish on your portfolio

Your final portfolio entry should contain four things: a live interactive Data Studio report, a public GitHub repository with documented SQL and pipeline code, a technical architecture/cost-performance report, and a business case study showing the decisions supported by the data.

The case study should lead with a measurable business question, explain the data and assumptions, show the analysis, and finish with a recommendation supported by evidence. Avoid presenting hypothetical business improvements as actual savings.

### Project costs

BigQuery currently offers a monthly free tier covering the first 1 TiB of on-demand query processing and 10 GiB of storage. Additional usage, storage, and some ML or supporting cloud services may incur charges. Data Studio's BigQuery connection requires a Cloud billing project. <Cite refs={["turn403621search25","turn403621search0","turn139367search13"]}/>

Start with a limited historical range and set query byte limits, billing budgets, and spending alerts before scaling.

---

## Final assessment

<box gap={2}>
  <grid columns={2} gap={3}>
    {#each [{label:"Enterprise relevance",score:5},{label:"Data engineering depth",score:5},{label:"Business decision-making",score:5},{label:"Visual storytelling",score:5}] as metric}
      <grid-item>
        <box gap={1}>
          <text weight="medium" size="sm">{metric.label}</text>
          <row gap="3px">
            {#each [1,2,3,4,5] as n}
              <icon name="star" size="sm" color={n<=metric.score?"default":"tertiary"} />
            {/each}
          </row>
        </box>
      </grid-item>
    {/each}
  </grid>
  <caption>My assessment of the proposed project scope, assuming all milestones are completed successfully.</caption>
</box>

I would prioritize FleetIQ over a typical sales, HR, or e-commerce dashboard for your portfolio because it provides a convincing combination of **real-world data scale, geographic analysis, SQL engineering, predictive modeling, operational decision-making, and business communication**.

It's the difference between showing a company that you know how to use BigQuery and Data Studio, and showing that you can take responsibility for an analytics system that supports important business decisions.

---
