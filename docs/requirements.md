# Requirements: Order-to-Delivery Performance

*Written for a portfolio project. The data is real. The stakeholders and their needs are a realistic scenario, not a request from Olist.*

## Problem

A marketplace connects thousands of independent sellers with customers across Brazil. When a package arrives late, customers blame the marketplace. Leaders need to know which step causes delays, who is responsible, and what to fix first.

## Stakeholders

| Stakeholder | Needs to decide |
|---|---|
| Head of Operations | Whether to focus on sellers or carriers |
| Seller support manager | Which sellers to contact |
| Logistics manager | Which states and months need a backup plan |
| Customer experience manager | When to warn customers about a delay |

## Metric definitions

| Metric | Definition |
|---|---|
| Delivered | Status is "delivered" and there is a delivery date |
| Late | Delivered after the promised date |
| Seller time | From payment approval to handing the package to the carrier |
| Carrier time | From the carrier receiving the package to delivery |
| Late shipment | The seller handed over the package after the shipping deadline |
| Preventable late delivery | A late delivery above the number expected from similar orders that shipped on time |

## User stories

**US-1.** As the Head of Operations, I want late deliveries split by cause, so that I put effort in the right place.
- Given an order the seller shipped by the deadline, when it arrives late, then it is not counted against the seller.
- *Delivered by:* Q2, Q4, Q5

**US-2.** As a seller support manager, I want sellers ranked by late shipments, so that I contact the ones who matter most.
- Given an order filled by several sellers, when sellers are ranked, then the order is left out, because the data can't show who was late.
- *Delivered by:* Q6, Q6b

**US-3.** As a logistics manager, I want late rates by state and month, so that I can plan for weak spots.
- Given a state with fewer than 500 deliveries, when states are ranked, then it is left out.
- *Delivered by:* Q7, Q8

**US-4.** As a customer experience manager, I want to know when ratings fall, so that I can contact customers in time.
- *Delivered by:* Q3

## Open questions for stakeholders

1. Which carriers handled each order? This is the most useful missing field.
2. Is the seller's shipping deadline set by the marketplace or by the seller?
3. Were there known carrier disruptions in February and March 2018?
