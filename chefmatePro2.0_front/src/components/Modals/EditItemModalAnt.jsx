import React, { useEffect, useState } from "react";
import {
  Modal, Form, Input, Select, Button, Upload,
  Row, Col, InputNumber, Space, Card, Divider, message
} from "antd";
import {
  UploadOutlined, SaveOutlined, CloseOutlined,
  PlusOutlined, DeleteOutlined
} from "@ant-design/icons";
import axios from "axios";
import { getHeaders, getAuthToken, getResolvedShopId } from "../../utility/getHeader";
import fetchData from "../../functions/fetchData";
import { COMMON_LIQUOR_UNITS, COMMON_BOTTLE_SIZES } from "../../utility/unitConversions";

const { Option } = Select;
const { TextArea } = Input;

// Resolve image URL the same way as the POS page
const resolveImageUrl = (img) => {
  if (!img) return null;
  const raw = img.filename || img.file_name || img.path || img.image_url || "";
  if (!raw) return null;
  if (/^https?:\/\//i.test(raw)) return raw;
  const name = raw.replace(/\\/g, "/").split("/").pop();
  const base = (process.env.REACT_APP_IMAGE_BASE_URL || "").replace(/\/+$/, "");
  return base ? `${base}/uploads/${name}` : `/uploads/${name}`;
};

const EditItemModalAnt = ({ isOpen, item, onItemUpdated, onClose }) => {
  const [form] = Form.useForm();
  const [loading, setLoading]             = useState(false);
  const [categories, setCategories]       = useState([]);
  const [subCategories, setSubCategories] = useState([]);
  const [taxes, setTaxes]                 = useState([]);
  const [unitsList, setUnitsList]         = useState([]);
  const [selectedCategory, setSelectedCategory] = useState(null);

  // Image states
  const [newImages, setNewImages]         = useState([]);
  const [existingImages, setExistingImages] = useState([]);

  // Unit configuration states (same as NewItemModalAnt)
  const [showUnitConfig, setShowUnitConfig] = useState(false);
  const [unitType, setUnitType]           = useState("simple");
  const [productUnits, setProductUnits]   = useState([]);
  const [stockableItems, setStockableItems] = useState([]);

  /* ── Load dropdown data once when opened ── */
  useEffect(() => {
    if (!isOpen) return;
    Promise.all([
      fetchData("categories", null, "id", {}),
      fetchData("taxes",      null, "id", {}),
      fetchData("units",      null, "id", {}),
      fetchData("items",      null, "id", { isstockable: "1" }).catch(() => []),
    ]).then(([cats, tax, units, stockable]) => {
      setCategories(cats  || []);
      setTaxes(tax        || []);
      setUnitsList(units  || []);
      setStockableItems(Array.isArray(stockable) ? stockable : []);
    }).catch(() => {});
  }, [isOpen]);

  /* ── Pre-fill form when item changes ── */
  useEffect(() => {
    if (!isOpen || !item) return;

    const catId = item.catid || item.cat_id || item.category_id || null;
    const isStockable = item.isstockable == 1 || item.isstockable === true;
    setSelectedCategory(catId);
    setShowUnitConfig(isStockable);

    // Load subcategories
    if (catId) {
      fetchData("subcategory", null, "id", { cat_id: catId })
        .then(subs => setSubCategories(subs || []))
        .catch(() => {});
    }

    // Load existing images
    fetchData("item_images", null, "id", { product_id: item.id })
      .then(imgs => setExistingImages(Array.isArray(imgs) ? imgs : []))
      .catch(() => setExistingImages([]));

    // Load existing units with prices if stockable
    if (isStockable && item.id) {
      axios.get(`/stock/units/${item.id}`, getHeaders())
        .then(res => {
          const units = Array.isArray(res.data?.data)
            ? res.data.data
            : Array.isArray(res.data) ? res.data : [];

          if (units.length > 0) {
            // Detect type: if any unit has ml_capacity it's convertible, else multiple/simple
            const hasMl = units.some(u => u.ml_capacity > 0);
            const detectedType = hasMl ? "convertible" : units.length > 1 ? "multiple" : "simple";
            setUnitType(detectedType);
            form.setFieldValue("unit_type", detectedType);

            setProductUnits(units.map(u => ({
              id:              u.id,                         // real DB id
              dbId:            u.id,                         // flag: this unit exists in DB
              unitName:        u.unit_name  || u.unitName  || "",
              mlCapacity:      u.ml_capacity ?? u.mlCapacity ?? 0,
              sellingPrice:    Number(u.selling_price ?? u.sellingPrice ?? 0),
              purchasePrice:   Number(u.purchase_price ?? u.purchasePrice ?? 0),
              unitType:        u.unit_type  || u.unitType  || "DERIVED",
              isBaseUnit:      u.is_base_unit == 1 || u.isBaseUnit === true,
              conversionFactor: Number(u.conversion_factor ?? u.conversionFactor ?? 1),
            })));
          }
        })
        .catch(() => {}); // silently ignore — user can still edit manually
    }

    form.setFieldsValue({
      iname:              item.iname        || "",
      item_code:          item.item_code    || "",
      unit:               item.unit         || undefined,
      tax:                item.tax != null  ? Number(item.tax) : undefined,
      mrp:                Number(item.mrp   || 0),
      offerprice:         Number(item.offerprice || 0),
      category:           catId             || undefined,
      subcat:             item.subcatid || item.subcat_id || item.subcategory_id || undefined,
      desc:               item.description  || item.desc || "",
      kayotee_commission: Number(item.kayotee_commission || 0),
      item_type:          item.item_type    || item.item_group || "",
      isstockable:        isStockable,
      unit_type:          "simple",   // overwritten above once units load
      linked_stock_item_id: item.linked_stock_item_id || undefined,
    });
  }, [isOpen, item, form]);

  /* ── Category change ── */
  const handleCategoryChange = async (categoryId) => {
    setSelectedCategory(categoryId);
    form.setFieldValue("subcat", undefined);
    try {
      const subs = await fetchData("subcategory", null, "id", { cat_id: categoryId });
      setSubCategories(subs || []);
    } catch {}
  };

  /* ── Stockable toggle ── */
  const handleStockableChange = (value) => {
    setShowUnitConfig(value === true || value === "true");
  };

  /* ── Unit type change ── */
  const handleUnitTypeChange = (value) => {
    setUnitType(value);
    if (value === "convertible") {
      setProductUnits(COMMON_LIQUOR_UNITS.map((u, idx) => ({
        id: idx, unitName: u.unit, mlCapacity: u.factor, sellingPrice: 0
      })));
    } else if (value === "multiple") {
      setProductUnits([{
        id: Date.now(), unitName: "", unitType: "BASE",
        conversionFactor: 1, mlCapacity: null,
        purchasePrice: 0, sellingPrice: 0, isBaseUnit: true
      }]);
    } else {
      setProductUnits([]);
    }
  };

  const addProductUnit = () => {
    if (unitType === "multiple") {
      setProductUnits(prev => [...prev, {
        id: Date.now(), unitName: "", unitType: "DERIVED",
        conversionFactor: 1, mlCapacity: null,
        purchasePrice: 0, sellingPrice: 0, isBaseUnit: false
      }]);
    } else {
      setProductUnits(prev => [...prev, {
        id: Date.now(), unitName: "", mlCapacity: 0, sellingPrice: 0
      }]);
    }
  };

  const removeProductUnit = (id) =>
    setProductUnits(prev => prev.filter(u => u.id !== id));

  const updateProductUnit = (id, field, value) =>
    setProductUnits(prev => prev.map(u => u.id === id ? { ...u, [field]: value } : u));

  /* ── Submit ── */
  const handleSubmit = async (values) => {
    if (!item?.id) return;
    setLoading(true);
    try {
      const payload = {
        updatedFields: {
          iname:              values.iname,
          item_code:          values.item_code || null,
          unit:               values.unit,
          tax:                values.tax,
          catid:              values.category,
          subcatid:           values.subcat   || null,
          description:        values.desc     || "",
          kayotee_commission: values.kayotee_commission || 0,
          isstockable:        values.isstockable ? 1 : 0,
          mrp:                values.mrp       || 0,
          offerprice:         values.offerprice || 0,
          item_type:          values.item_type  || "",
          linked_stock_item_id: values.linked_stock_item_id || null,
        },
        where: { id: item.id },
      };

      await axios.put("/updatedata/items", payload, getHeaders());

      // Update each existing unit that came from DB (has dbId)
      const dbUnits = productUnits.filter(u => u.dbId);
      if (dbUnits.length > 0) {
        await Promise.all(dbUnits.map(u =>
          axios.put("/updatedata/product_units", {
            updatedFields: {
              unit_name:         u.unitName        || "",
              selling_price:     Number(u.sellingPrice   || 0),
              purchase_price:    Number(u.purchasePrice  || 0),
              ml_capacity:       u.mlCapacity != null ? Number(u.mlCapacity) : null,
              conversion_factor: Number(u.conversionFactor || 1),
            },
            where: { id: u.dbId },
          }, getHeaders()).catch(e => console.warn(`Unit ${u.dbId} update failed:`, e.message))
        ));
      }

      // Upload new images if any
      if (newImages.length > 0) {
        const formData = new FormData();
        newImages.forEach(f => formData.append("images", f));
        formData.append("product_id", item.id);
        const token  = getAuthToken();
        const shopId = getResolvedShopId();
        await axios.post("/addnewproduct/item_images", formData, {
          headers: { Authorization: token && !token.startsWith("Bearer ") ? `Bearer ${token}` : token },
          ...(shopId ? { params: { shop_id: shopId } } : {}),
        });
      }

      message.success("Item updated successfully!");
      if (onItemUpdated) onItemUpdated();
      handleClose();
    } catch (err) {
      message.error("Update failed: " + (err.response?.data?.message || err.message));
    } finally {
      setLoading(false);
    }
  };

  const handleClose = () => {
    form.resetFields();
    setNewImages([]);
    setExistingImages([]);
    setSubCategories([]);
    setSelectedCategory(null);
    setShowUnitConfig(false);
    setUnitType("simple");
    setProductUnits([]);
    onClose();
  };

  const uploadProps = {
    beforeUpload: (file) => { setNewImages(prev => [...prev, file]); return false; },
    onRemove:     (file) => { setNewImages(prev => prev.filter(f => f.uid !== file.uid)); },
    fileList: newImages,
  };

  return (
    <Modal
      title={`Edit Item${item ? ` — ${item.iname}` : ""}`}
      open={isOpen}
      onCancel={handleClose}
      width={900}
      footer={null}
      destroyOnClose
    >
      <Form form={form} layout="vertical" onFinish={handleSubmit}>
        <Row gutter={16}>
          <Col xs={24} sm={12}>
            <Form.Item label="Item Name" name="iname"
              rules={[{ required: true, message: "Please enter item name" }]}>
              <Input placeholder="Item name" />
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Item Code / Barcode" name="item_code">
              <Input placeholder="e.g. JD-750 or barcode" />
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Unit" name="unit"
              rules={[{ required: true, message: "Please select unit" }]}>
              <Select placeholder="Select Unit" showSearch>
                {unitsList.map(u => <Option key={u.id} value={u.name}>{u.name}</Option>)}
              </Select>
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Tax" name="tax"
              rules={[{ required: true, message: "Please select tax" }]}>
              <Select placeholder="Select Tax">
                {taxes.map(t => (
                  <Option key={t.id} value={Number(t.taxvalue)}>
                    {t.taxname} ({t.taxvalue}%)
                  </Option>
                ))}
              </Select>
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="MRP" name="mrp"
              rules={[{ required: true, message: "Please enter MRP" }]}>
              <InputNumber placeholder="MRP" min={0} step={0.01} precision={2}
                style={{ width: "100%" }} />
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Selling Price" name="offerprice"
              rules={[{ required: true, message: "Please enter selling price" }]}>
              <InputNumber placeholder="Selling price" min={0} step={0.01} precision={2}
                style={{ width: "100%" }} />
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Category" name="category"
              rules={[{ required: true, message: "Please select category" }]}>
              <Select placeholder="Select Category" onChange={handleCategoryChange} showSearch>
                {categories.map(c => <Option key={c.id} value={c.id}>{c.name}</Option>)}
              </Select>
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Sub Category" name="subcat">
              <Select placeholder="Select Sub Category" disabled={!selectedCategory} allowClear>
                {subCategories.map(s => <Option key={s.id} value={s.id}>{s.subcat}</Option>)}
              </Select>
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Item Type (Food / Bar / Shisha)" name="item_type">
              <Select placeholder="Select item type" allowClear>
                <Option value="food">Food</Option>
                <Option value="bar">Bar</Option>
                <Option value="ant">Ant / Alcohol</Option>
                <Option value="shisha">Shisha</Option>
                <Option value="">Other</Option>
              </Select>
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Kayotee Commission (฿)" name="kayotee_commission"
              tooltip="Flat commission amount per unit for kayotees">
              <InputNumber placeholder="0.00" min={0} step={0.01} precision={2}
                style={{ width: "100%" }} />
            </Form.Item>
          </Col>

          <Col xs={24} sm={12}>
            <Form.Item label="Is Stockable?" name="isstockable">
              <Select onChange={handleStockableChange}>
                <Option value={false}>No</Option>
                <Option value={true}>Yes</Option>
              </Select>
            </Form.Item>
          </Col>

          <Col xs={24}>
            <Form.Item label="Description" name="desc">
              <TextArea rows={2} placeholder="Item description" />
            </Form.Item>
          </Col>
        </Row>

        {/* ── Unit Configuration (same as Add New Item) ── */}
        {showUnitConfig && (
          <>
            <Divider>Unit Configuration</Divider>
            <Row gutter={16}>
              <Col xs={24} sm={12}>
                <Form.Item label="Unit Type" name="unit_type">
                  <Select onChange={handleUnitTypeChange}>
                    <Option value="simple">Simple (Single Unit)</Option>
                    <Option value="multiple">Multiple Units (Cases/Cans/Bottles)</Option>
                    <Option value="convertible">Convertible (Liquor with ML)</Option>
                  </Select>
                </Form.Item>
              </Col>

              {unitType === "convertible" && (
                <Col xs={24} sm={12}>
                  <Form.Item label="Bottle Capacity (ML)" name="bottle_capacity_ml"
                    rules={[{ required: true, message: "Please select bottle capacity" }]}>
                    <Select placeholder="Select Bottle Size">
                      {COMMON_BOTTLE_SIZES.map((size, idx) => (
                        <Option key={idx} value={size.value}>{size.label}</Option>
                      ))}
                    </Select>
                  </Form.Item>
                </Col>
              )}

              <Col xs={24} sm={12}>
                <Form.Item
                  label="Share Stock With"
                  name="linked_stock_item_id"
                  tooltip="Use this when the same physical stock is also listed under another item (e.g. Beer listed separately under Beer category and Lady Drink category). Adding/selling stock on either listing will update both."
                >
                  <Select
                    placeholder="None - tracks its own stock"
                    allowClear
                    showSearch
                    optionFilterProp="children"
                  >
                    {stockableItems
                      .filter((it) => it.id !== item?.id)
                      .map((it) => (
                        <Option key={it.id} value={it.id}>
                          {it.iname || it.item_name || it.name}
                        </Option>
                      ))}
                  </Select>
                </Form.Item>
              </Col>
            </Row>

            {/* Convertible units */}
            {unitType === "convertible" && productUnits.length > 0 && (
              <Card title="Sale Units Configuration" size="small">
                {productUnits.map(unit => (
                  <Row gutter={8} key={unit.id} style={{ marginBottom: 8 }}>
                    <Col span={10}>
                      <Input placeholder="Unit name (e.g., 30ML Peg)" value={unit.unitName}
                        onChange={e => updateProductUnit(unit.id, "unitName", e.target.value)} />
                    </Col>
                    <Col span={6}>
                      <InputNumber placeholder="ML" value={unit.mlCapacity}
                        onChange={v => updateProductUnit(unit.id, "mlCapacity", v)}
                        style={{ width: "100%" }} />
                    </Col>
                    <Col span={6}>
                      <InputNumber placeholder="Price" value={unit.sellingPrice}
                        onChange={v => updateProductUnit(unit.id, "sellingPrice", v)}
                        prefix="฿" style={{ width: "100%" }} />
                    </Col>
                    <Col span={2}>
                      <Button type="text" danger icon={<DeleteOutlined />}
                        onClick={() => removeProductUnit(unit.id)} />
                    </Col>
                  </Row>
                ))}
                <Button type="dashed" onClick={addProductUnit} icon={<PlusOutlined />} block
                  style={{ marginTop: 8 }}>
                  Add Sale Unit
                </Button>
              </Card>
            )}

            {/* Multiple units */}
            {unitType === "multiple" && (
              <Card title="Multiple Units Configuration" size="small" style={{ marginTop: 16 }}>
                <Space direction="vertical" style={{ width: "100%" }}>
                  {productUnits.map((unit, index) => (
                    <Card key={unit.id} type="inner" size="small"
                      title={`Unit ${index + 1}`}
                      extra={productUnits.length > 1 && (
                        <Button type="text" danger icon={<DeleteOutlined />}
                          onClick={() => removeProductUnit(unit.id)} />
                      )}>
                      <Row gutter={8}>
                        <Col span={8}>
                          <label>Unit Name</label>
                          <Input placeholder="e.g., Crate, Can, Bottle" value={unit.unitName}
                            onChange={e => updateProductUnit(unit.id, "unitName", e.target.value)} />
                        </Col>
                        <Col span={6}>
                          <label>Unit Type</label>
                          <Select value={unit.unitType}
                            onChange={v => updateProductUnit(unit.id, "unitType", v)}
                            style={{ width: "100%" }}>
                            <Option value="BASE">BASE</Option>
                            <Option value="DERIVED">DERIVED</Option>
                          </Select>
                        </Col>
                        <Col span={5}>
                          <label>Conversion</label>
                          <InputNumber placeholder="Factor" value={unit.conversionFactor}
                            onChange={v => updateProductUnit(unit.id, "conversionFactor", v)}
                            min={0} step={0.01} style={{ width: "100%" }}
                            disabled={unit.unitType === "BASE"} />
                        </Col>
                        <Col span={5}>
                          <label>ML Capacity</label>
                          <InputNumber placeholder="Optional" value={unit.mlCapacity}
                            onChange={v => updateProductUnit(unit.id, "mlCapacity", v)}
                            min={0} style={{ width: "100%" }} />
                        </Col>
                      </Row>
                      <Row gutter={8} style={{ marginTop: 8 }}>
                        <Col span={8}>
                          <label>Purchase Price</label>
                          <InputNumber placeholder="Purchase Price" value={unit.purchasePrice}
                            onChange={v => updateProductUnit(unit.id, "purchasePrice", v)}
                            prefix="฿" min={0} step={0.01} style={{ width: "100%" }} />
                        </Col>
                        <Col span={8}>
                          <label>Selling Price</label>
                          <InputNumber placeholder="Selling Price" value={unit.sellingPrice}
                            onChange={v => updateProductUnit(unit.id, "sellingPrice", v)}
                            prefix="฿" min={0} step={0.01} style={{ width: "100%" }} />
                        </Col>
                        <Col span={8}>
                          <label>Is Base Unit?</label>
                          <Select value={unit.isBaseUnit}
                            onChange={v => updateProductUnit(unit.id, "isBaseUnit", v)}
                            style={{ width: "100%" }}>
                            <Option value={true}>Yes</Option>
                            <Option value={false}>No</Option>
                          </Select>
                        </Col>
                      </Row>
                    </Card>
                  ))}
                  <Button type="dashed" onClick={addProductUnit} icon={<PlusOutlined />} block>
                    Add Another Unit
                  </Button>
                </Space>
              </Card>
            )}
          </>
        )}

        {/* ── Current Images ── */}
        <Divider orientation="left">Current Images</Divider>
        {existingImages.length === 0 ? (
          <p style={{ color: "#9ca3af", fontSize: 13, marginBottom: 12 }}>No images saved yet.</p>
        ) : (
          <div style={{ display: "flex", gap: 10, flexWrap: "wrap", marginBottom: 16 }}>
            {existingImages.map((img, i) => {
              const src = resolveImageUrl(img);
              return src ? (
                <img key={img.id || i} src={src} alt="item"
                  style={{ width: 80, height: 80, objectFit: "cover", borderRadius: 10,
                    border: "1px solid #e5e7eb", background: "#f9fafb" }}
                  onError={e => { e.target.style.display = "none"; }} />
              ) : null;
            })}
          </div>
        )}

        {/* ── Add New Images ── */}
        <Divider orientation="left">Add New Images</Divider>
        <Form.Item>
          <Upload {...uploadProps} listType="picture-card" multiple>
            <div><UploadOutlined /><div style={{ marginTop: 6 }}>Upload</div></div>
          </Upload>
        </Form.Item>

        <Form.Item style={{ marginBottom: 0 }}>
          <Space>
            <Button type="primary" htmlType="submit" loading={loading} icon={<SaveOutlined />}>
              Update
            </Button>
            <Button onClick={handleClose} icon={<CloseOutlined />}>Cancel</Button>
          </Space>
        </Form.Item>
      </Form>
    </Modal>
  );
};

export default EditItemModalAnt;