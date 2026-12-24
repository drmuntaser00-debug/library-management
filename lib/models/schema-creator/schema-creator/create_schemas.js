const axios = require("axios");

// 🔗 رابط REST API
const BASE_URL = "https://parseapi.back4app.com";
const SCHEMA_URL = `${BASE_URL}/schemas`;

// 🟢 استخدم Master Key
const HEADERS = {
  "X-Parse-Application-Id": "hkVolgUWhcLQxNka0GTCz5WDIefy4sfWPdtRykAS",
  "X-Parse-Master-Key": "8DsqYkQOf906lrDsToM8YUIn1ieQpt57HVXdpJGp",
  "Content-Type": "application/json",
};

// تعريف الجداول
const schemas = [
  {
    className: "Products",
    fields: {
      product_id: { type: "String" },
      name: { type: "String" },
      barcode: { type: "String" },
      category: { type: "String" },
      buyPrice: { type: "Number" },
      sellPrice: { type: "Number" },
      stock: { type: "Number" },
      minStock: { type: "Number" },
      unit: { type: "String" },
      description: { type: "String" },
      stockHistory: { type: "Array" }
    }
  },
  {
    className: "Subscribers",
    fields: {
      subscriber_id: { type: "String" },
      name: { type: "String" },
      phone: { type: "String" },
      registration_date: { type: "String" },
      last_updated: { type: "String" },
      status: { type: "String" },
      debts: { type: "Number" },
      payment_history: { type: "Array" },
      last_payment_date: { type: "String" }
    }
  },
  {
    className: "Sales",
    fields: {
      date: { type: "String" },
      items: { type: "Array" },
      totalAmount: { type: "Number" },
      paidAmount: { type: "Number" },
      remainingAmount: { type: "Number" },
      paymentMethod: { type: "String" },
      subscriberId: { type: "String" },
      subscriberName: { type: "String" }
    }
  },
  {
    className: "Financials",
    fields: {
      totalRevenue: { type: "Number" },
      totalExpenses: { type: "Number" },
      profitLoss: { type: "Number" }
    }
  }
];

// 🗑️ دالة لحذف الكلاس إذا موجود
async function deleteSchema(className) {
  try {
    await axios.delete(`${SCHEMA_URL}/${className}`, { headers: HEADERS });
    console.log(`🗑️ تم حذف الكلاس: ${className}`);
  } catch (err) {
    if (err.response && err.response.status === 404) {
      console.log(`⚠️ الكلاس ${className} غير موجود`);
    } else {
      console.error(err.message);
    }
  }
}

// 📊 تحديث المالية بعد البيع
async function updateFinancials(sale) {
  try {
    // جلب آخر سجل مالي
    const res = await axios.get(`${BASE_URL}/classes/Financials`, {
      headers: HEADERS,
      params: { order: "-createdAt", limit: 1 }
    });

    let financial = res.data.results[0];

    // حساب التكلفة الفعلية
    let totalCost = 0;
    for (const item of sale.items) {
      const prodRes = await axios.get(`${BASE_URL}/classes/Products`, {
        headers: HEADERS,
        params: { where: JSON.stringify({ product_id: item.productId }) }
      });
      if (prodRes.data.results.length > 0) {
        const product = prodRes.data.results[0];
        totalCost += product.buyPrice * item.qty;
      }
    }

    const revenue = sale.paidAmount;
    const profit = revenue - totalCost;

    if (financial) {
      await axios.put(`${BASE_URL}/classes/Financials/${financial.objectId}`, {
        totalRevenue: (financial.totalRevenue || 0) + revenue,
        totalExpenses: (financial.totalExpenses || 0) + totalCost,
        profitLoss: (financial.profitLoss || 0) + profit
      }, { headers: HEADERS });
      console.log("💰 تم تحديث Financials");
    } else {
      await axios.post(`${BASE_URL}/classes/Financials`, {
        totalRevenue: revenue,
        totalExpenses: totalCost,
        profitLoss: profit
      }, { headers: HEADERS });
      console.log("💰 تمت إضافة Financials جديد");
    }
  } catch (error) {
    console.error("❌ خطأ في تحديث المالية:", error.response?.data || error.message);
  }
}

// ➕ إضافة بيانات أولية
async function insertSeedData() {
  try {
    // منتجات
    const products = [
      {
        product_id: "P001",
        name: "سكر",
        barcode: "1234567890123",
        category: "مواد غذائية",
        buyPrice: 500,
        sellPrice: 700,
        stock: 100,
        minStock: 20,
        unit: "كجم",
        description: "سكر أبيض فاخر",
        stockHistory: []
      },
      {
        product_id: "P002",
        name: "زيت",
        barcode: "9876543210987",
        category: "مواد غذائية",
        buyPrice: 1500,
        sellPrice: 2000,
        stock: 50,
        minStock: 10,
        unit: "لتر",
        description: "زيت دوار الشمس",
        stockHistory: []
      }
    ];

    for (const product of products) {
      await axios.post(`${BASE_URL}/classes/Products`, product, { headers: HEADERS });
      console.log(`✅ تمت إضافة المنتج: ${product.name}`);
    }

    // مشترك
    const subscriber = {
      subscriber_id: "S001",
      name: "أحمد محمد",
      phone: "0912345678",
      registration_date: new Date().toISOString(),
      last_updated: new Date().toISOString(),
      status: "نشط",
      debts: 0,
      payment_history: [],
      last_payment_date: null
    };

    await axios.post(`${BASE_URL}/classes/Subscribers`, subscriber, { headers: HEADERS });
    console.log(`✅ تمت إضافة المشترك: ${subscriber.name}`);

    // عملية بيع
    const sale = {
      date: new Date().toISOString(),
      items: [
        { productId: "P001", qty: 2, price: 700 },
        { productId: "P002", qty: 1, price: 2000 }
      ],
      totalAmount: 3400,
      paidAmount: 3000,
      remainingAmount: 400,
      paymentMethod: "كاش",
      subscriberId: "S001",
      subscriberName: "أحمد محمد"
    };

    await axios.post(`${BASE_URL}/classes/Sales`, sale, { headers: HEADERS });
    console.log("✅ تمت إضافة عملية بيع");

    // تحديث المالية
    await updateFinancials(sale);

  } catch (error) {
    console.error("❌ خطأ في Seed Data:", error.response?.data || error.message);
  }
}

// 🛠️ إنشاء الجداول
async function createSchemas() {
  for (const schema of schemas) {
    await deleteSchema(schema.className);
    try {
      console.log(`➡️ إنشاء الكلاس: ${schema.className}`);
      await axios.post(SCHEMA_URL, schema, { headers: HEADERS });
      console.log(`✅ تم إنشاء ${schema.className}`);
    } catch (error) {
      console.error(`❌ خطأ في ${schema.className}:`, error.response?.data?.error || error.message);
    }
  }
  await insertSeedData();
}

createSchemas();
