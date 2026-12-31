# Firestore schema

`restaurantId` is the URL slug itself (for example `chai-junction`), which makes slugs unique
without a second lookup collection.

| Path | Who reads | Who writes |
|---|---|---|
| `restaurants/{slug}` | anyone (`get` only, no listing) | owner; counter by Functions |
| `restaurants/{slug}/private/config` | owner | owner; Functions |
| `restaurants/{slug}/tables/{tableNo}` | anyone (active only) | owner; status by Functions |
| `restaurants/{slug}/menuItems/{itemId}` | anyone (visible only) | owner; stock by Functions |
| `owners/{uid}` | that user | that user (must own the restaurant) |
| `orders/{orderId}` | owner | Functions |
| `tableSessions/{sessionId}` | owner | Functions |
| `serviceRequests/{id}` | owner | Functions; owner may mark `resolved` |
| `dishRequests/{id}` | owner | Functions |
| `idempotency/{hash}`, `rateLimits/{hash}` | nobody | Functions |

## restaurants/{slug}
`slug, name, tagline, isOpen, kitchenStatus(open|busy|paused), phone, address, currency("INR"),
defaultPrepMinutes, activeOrderCounter, publicBaseUrl, updatedAt`,
`settings{allowDineIn, allowTakeaway, enableTableTab, requireTablePin, orderApprovalMode(auto|manual),
taxPercent, serviceChargePercent, enableCallWaiter}`

## private/config
`ownerUid, tablePin, fcmTokens[], counterDate` (IST day of `activeOrderCounter`)

## tables/{tableNo}
`tableNo, label, capacity, isActive, currentSessionId, status(free|occupied|bill_requested)`

## menuItems/{itemId}
`name, description, category, imageUrl, price, isVisible, isRecommended, dietType(veg|non_veg|egg),
spiceLevel(none|mild|medium|spicy), tags[], prepTimeMinutes, servingInfo, isAvailable,
availabilityMode(toggle|daily_batch), remainingQty, lowQtyThreshold, unavailableReason,
availableAgainAt, autoSoldOut, portions[{id,label,priceDelta}], addons[{id,label,price}],
dishRequestCount`

`autoSoldOut` marks a dish that ran out through orders, so a rejected order can bring it back.

## tableSessions/{sessionId}
`restaurantId, tableNo, sessionCode, status(open|bill_requested|paid_closed), orderIds[],
runningTotal, openedAt, closedAt`

## orders/{orderId}
`restaurantId, restaurantSlug, sessionId, trackingCode, tokenNumber("#14"), roundNumber,
idempotencyKey, orderType(dine_in|takeaway), tableNo, customerName, customerPhone,
items[{itemId,name,dietType,portionLabel,addonLabels,unitPrice,qty,cookingNote,itemStatus,lineTotal}],
subtotal, taxAmount, serviceChargeAmount, total, taxPercent, serviceChargePercent,
estimatedWaitMinutes, paymentMode, paymentStatus, status, acknowledged, statusHistory[],
rejectionReason, createdAt, updatedAt`

`status`: `new → accepted → preparing → ready → served_completed`, or `rejected` / `cancelled`.
With `orderApprovalMode: auto` an order starts as `accepted`. `acknowledged` stays `false` until the
kitchen acts on the order; the app's repeating chime follows it.

Tax and service charge are both calculated on the subtotal.

## serviceRequests/{id}
`restaurantId, tableNo, type(call_waiter|request_bill|water), status(open|resolved), createdAt, resolvedAt`

## dishRequests/{id}
`restaurantId, itemId, itemName, note, phone, createdAt`

`idempotency` and `rateLimits` grow over time. Add a Firestore TTL policy on them for a busy project.
