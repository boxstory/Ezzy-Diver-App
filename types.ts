export enum OrderStatus {
  PENDING = 'Pending',
  IN_PROGRESS = 'In Progress',
  DELIVERED = 'Delivered',
  FAILED = 'Failed',
  POSTPONED = 'Postponed',
}

export interface Order {
  id: string;
  recipientName: string;
  address: string;
  city: string;
  zipCode: string;
  deliveryWindow: string;
  pickupAddress: string;
  pickupCity: string;
  pickupZipCode: string;
  pickupWindow: string;
  status: OrderStatus;
  items: { name: string; quantity: number }[];
  completedAt?: string; // ISO date string
  failureReason?: string;
  proofOfDeliveryUrl?: string; // URL or base64 string of the image
}

export interface User {
  id: string;
  name: string;
  email: string;
  role: 'driver';
}