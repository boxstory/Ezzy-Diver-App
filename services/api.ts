import { Order, OrderStatus, User } from '../types';

const MOCK_ORDERS: Order[] = [
  {
    id: 'ORD-001',
    recipientName: 'John Doe',
    address: '123 Maple Street',
    city: 'Springfield',
    zipCode: '12345',
    deliveryWindow: '10:00 AM - 12:00 PM',
    pickupAddress: '100 Main St',
    pickupCity: 'Springfield',
    pickupZipCode: '12345',
    pickupWindow: '8:00 AM - 9:00 AM',
    status: OrderStatus.PENDING,
    items: [
      { name: 'Large Box', quantity: 1 },
      { name: 'Small Envelope', quantity: 2 },
    ],
  },
  {
    id: 'ORD-002',
    recipientName: 'Jane Smith',
    address: '456 Oak Avenue',
    city: 'Springfield',
    zipCode: '12345',
    deliveryWindow: '11:00 AM - 1:00 PM',
    pickupAddress: '200 Commerce Way',
    pickupCity: 'Springfield',
    pickupZipCode: '12345',
    pickupWindow: '9:00 AM - 10:00 AM',
    status: OrderStatus.PENDING,
    items: [{ name: 'Medium Parcel', quantity: 3 }],
  },
  {
    id: 'ORD-003',
    recipientName: 'Peter Jones',
    address: '789 Pine Lane',
    city: 'Shelbyville',
    zipCode: '54321',
    deliveryWindow: '1:00 PM - 3:00 PM',
    pickupAddress: '300 Industrial Park',
    pickupCity: 'Shelbyville',
    pickupZipCode: '54321',
    pickupWindow: '11:00 AM - 12:00 PM',
    status: OrderStatus.IN_PROGRESS,
    items: [{ name: 'Electronics Kit', quantity: 1 }],
  },
  {
    id: 'ORD-004',
    recipientName: 'Mary Williams',
    address: '101 Birch Road',
    city: 'Springfield',
    zipCode: '12345',
    deliveryWindow: '2:00 PM - 4:00 PM',
     pickupAddress: '100 Main St',
    pickupCity: 'Springfield',
    pickupZipCode: '12345',
    pickupWindow: '12:00 PM - 1:00 PM',
    status: OrderStatus.PENDING,
    items: [{ name: 'Clothing Bag', quantity: 1 }],
  },
  {
    id: 'ORD-005',
    recipientName: 'David Brown',
    address: '212 Cedar Blvd',
    city: 'Shelbyville',
    zipCode: '54321',
    deliveryWindow: '9:00 AM - 11:00 AM',
    pickupAddress: '300 Industrial Park',
    pickupCity: 'Shelbyville',
    pickupZipCode: '54321',
    pickupWindow: '7:00 AM - 8:00 AM',
    status: OrderStatus.DELIVERED,
    items: [{ name: 'Document Tube', quantity: 1 }],
    completedAt: new Date(Date.now() - 86400000).toISOString(), // Yesterday
    proofOfDeliveryUrl: 'https://i.imgur.com/k8S43dG.jpeg',
  },
  {
    id: 'ORD-006',
    recipientName: 'Susan Miller',
    address: '333 Elm Street',
    city: 'Springfield',
    zipCode: '12345',
    deliveryWindow: 'Yesterday',
    pickupAddress: '200 Commerce Way',
    pickupCity: 'Springfield',
    pickupZipCode: '12345',
    pickupWindow: 'Yesterday',
    status: OrderStatus.FAILED,
    items: [{ name: 'Fragile Vase', quantity: 1 }],
    completedAt: new Date(Date.now() - 86400000 * 2).toISOString(), // 2 days ago
    failureReason: 'Recipient was not home to sign for the package. No safe place to leave it.',
  },
  {
    id: 'ORD-007',
    recipientName: 'Michael Davis',
    address: '444 Spruce Way',
    city: 'Springfield',
    zipCode: '12345',
    deliveryWindow: 'Yesterday',
    pickupAddress: '100 Main St',
    pickupCity: 'Springfield',
    pickupZipCode: '12345',
    pickupWindow: 'Yesterday',
    status: OrderStatus.DELIVERED,
    items: [{ name: 'Book Set', quantity: 1 }],
    completedAt: new Date(Date.now() - 86400000).toISOString(), // Yesterday
  },
];

// Simulate API latency
const delay = (ms: number) => new Promise(res => setTimeout(res, ms));

const findOrder = (orderId: string) => {
    const orderIndex = MOCK_ORDERS.findIndex(o => o.id === orderId);
    if (orderIndex === -1) {
        throw new Error('Order not found');
    }
    return orderIndex;
}

export const api = {
  login: async (email: string, password: string): Promise<User> => {
    await delay(1000);
    if (email.toLowerCase() === 'driver@3pl.com' && password === 'password123') {
      return {
        id: 'user-1',
        name: 'Alex Ray',
        email: 'driver@3pl.com',
        role: 'driver',
      };
    }
    throw new Error('Invalid credentials');
  },

  getOrders: async (): Promise<Order[]> => {
    await delay(1200);
    // Return a copy to prevent mutation of the mock data
    return JSON.parse(JSON.stringify(MOCK_ORDERS));
  },

  updateOrderStatus: async (orderId: string, status: OrderStatus): Promise<Order> => {
    await delay(500);
    const orderIndex = findOrder(orderId);
    MOCK_ORDERS[orderIndex].status = status;
    if (status === OrderStatus.DELIVERED || status === OrderStatus.FAILED) {
      MOCK_ORDERS[orderIndex].completedAt = new Date().toISOString();
    } else {
      delete MOCK_ORDERS[orderIndex].completedAt;
      delete MOCK_ORDERS[orderIndex].failureReason;
      delete MOCK_ORDERS[orderIndex].proofOfDeliveryUrl;
    }
    return { ...MOCK_ORDERS[orderIndex] };
  },

  addProofOfDelivery: async (orderId: string, proofUrl: string): Promise<Order> => {
    await delay(800);
    const orderIndex = findOrder(orderId);
    MOCK_ORDERS[orderIndex].proofOfDeliveryUrl = proofUrl;
    MOCK_ORDERS[orderIndex].status = OrderStatus.DELIVERED;
    MOCK_ORDERS[orderIndex].completedAt = new Date().toISOString();
    return { ...MOCK_ORDERS[orderIndex] };
  },

  addOrderFailureReason: async (orderId: string, reason: string): Promise<Order> => {
    await delay(500);
    const orderIndex = findOrder(orderId);
    MOCK_ORDERS[orderIndex].failureReason = reason;
    MOCK_ORDERS[orderIndex].status = OrderStatus.FAILED;
    MOCK_ORDERS[orderIndex].completedAt = new Date().toISOString();
    return { ...MOCK_ORDERS[orderIndex] };
  },
  
  postponeOrder: async (orderId: string, newDate: string, newTime: string): Promise<Order> => {
    await delay(500);
    const orderIndex = findOrder(orderId);
    const date = new Date(newDate).toLocaleDateString('en-us', { weekday:"long", year:"numeric", month:"short", day:"numeric"}) 
    MOCK_ORDERS[orderIndex].deliveryWindow = `${date} at ${newTime}`;
    MOCK_ORDERS[orderIndex].status = OrderStatus.POSTPONED;
    return { ...MOCK_ORDERS[orderIndex] };
  }
};