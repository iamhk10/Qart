'use strict';
// The "chai-junction" demo restaurant, shared by the seed script and the tests.

const restaurant = {
  slug: 'chai-junction',
  name: 'Chai Junction',
  tagline: 'Kadak chai and fresh snacks',
  isOpen: true,
  kitchenStatus: 'open',
  phone: '9876543210',
  address: 'Station Road, near City Park',
  currency: 'INR',
  defaultPrepMinutes: 15,
  settings: {
    allowDineIn: true,
    allowTakeaway: true,
    enableTableTab: true,
    requireTablePin: false,
    orderApprovalMode: 'manual',
    taxPercent: 5,
    serviceChargePercent: 0,
    enableCallWaiter: true,
  },
  activeOrderCounter: 0,
  publicBaseUrl: '',
};

const HALF_FULL = [
  { id: 'half', label: 'Half', priceDelta: 0 },
  { id: 'full', label: 'Full', priceDelta: 80 },
];

function dish(id, category, name, price, extra = {}) {
  return [id, {
    name,
    description: '',
    category,
    imageUrl: '',
    price,
    isVisible: true,
    isRecommended: false,
    dietType: 'veg',
    spiceLevel: 'none',
    tags: [],
    prepTimeMinutes: 10,
    servingInfo: '',
    isAvailable: true,
    availabilityMode: 'toggle',
    remainingQty: null,
    lowQtyThreshold: 3,
    unavailableReason: '',
    availableAgainAt: '',
    autoSoldOut: false,
    portions: [],
    addons: [],
    dishRequestCount: 0,
    ...extra,
  }];
}

const menuItems = [
  dish('masala-chai', 'Beverages', 'Masala Chai', 20, {
    description: 'Ginger and cardamom milk tea', prepTimeMinutes: 5, tags: ['Bestseller'],
    portions: [{ id: 'regular', label: 'Regular', priceDelta: 0 }, { id: 'large', label: 'Large', priceDelta: 10 }],
  }),
  dish('cold-coffee', 'Beverages', 'Cold Coffee', 80, {
    description: 'Thick chilled coffee', prepTimeMinutes: 6,
    addons: [{ id: 'ice-cream', label: 'Ice Cream Scoop', price: 30 }],
  }),
  dish('lemon-soda', 'Beverages', 'Fresh Lemon Soda', 45, { prepTimeMinutes: 4 }),
  dish('paneer-tikka', 'Starters', 'Paneer Tikka', 180, {
    description: 'Char-grilled cottage cheese with mint chutney', spiceLevel: 'medium',
    prepTimeMinutes: 18, servingInfo: 'Serves 2', isRecommended: true, tags: ['Chef Special', 'Jain Available'],
    addons: [{ id: 'butter', label: 'Butter', price: 20 }],
  }),
  dish('veg-sandwich', 'Snacks', 'Grilled Veg Sandwich', 70, {
    tags: ['Jain Available'],
    addons: [{ id: 'cheese', label: 'Extra Cheese', price: 25 }],
  }),
  dish('samosa', 'Snacks', 'Samosa (2 pc)', 30, {
    spiceLevel: 'mild', isAvailable: false, unavailableReason: 'Sold out today',
    availableAgainAt: 'Evening 5:00 PM',
  }),
  dish('egg-bhurji', 'Mains', 'Egg Bhurji with Pav', 90, { dietType: 'egg', spiceLevel: 'medium', prepTimeMinutes: 12 }),
  dish('chicken-biryani', 'Mains', 'Chicken Dum Biryani', 160, {
    dietType: 'non_veg', spiceLevel: 'spicy', prepTimeMinutes: 20, portions: HALF_FULL,
    description: 'Slow-cooked basmati rice and chicken', tags: ['Today\'s Special'],
    availabilityMode: 'daily_batch', remainingQty: 6, lowQtyThreshold: 3,
    addons: [{ id: 'raita', label: 'Raita', price: 25 }],
  }),
  dish('butter-chicken', 'Mains', 'Butter Chicken', 240, {
    dietType: 'non_veg', spiceLevel: 'mild', prepTimeMinutes: 25, servingInfo: 'Serves 2',
    isAvailable: false, unavailableReason: 'Prep finished', availableAgainAt: 'Dinner 7:00 PM',
  }),
  dish('dal-rice', 'Mains', 'Dal Tadka Rice', 110, { spiceLevel: 'mild', tags: ['Jain Available'] }),
  dish('gulab-jamun', 'Desserts', 'Gulab Jamun (2 pc)', 50, {
    availabilityMode: 'daily_batch', remainingQty: 4, prepTimeMinutes: 3,
  }),
  dish('kulfi', 'Desserts', 'Malai Kulfi', 60, { prepTimeMinutes: 3 }),
];

const tables = ['01', '02', '03', '04', '05', '06'].map((tableNo) => ({
  tableNo, label: `Table ${tableNo}`, capacity: 4, isActive: true, currentSessionId: null, status: 'free',
}));

module.exports = { restaurant, menuItems, tables };
