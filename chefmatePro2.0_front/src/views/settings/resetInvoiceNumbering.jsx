import React, { useEffect, useState } from "react";
import axios from "axios";
import { Card, Button, Modal, Input, Alert, Typography, Spin, message } from "antd";
import { WarningOutlined } from "@ant-design/icons";
import Layout from "../../layout/Layout";
import Header from "../../components/Header";
import { getHeaders, getResolvedShopId } from "../../utility/getHeader";
import { getUserType } from "../../utility/auth";
import fetchData from "../../functions/fetchData";

const { Text } = Typography;
const ALLOWED_TYPES = ["admin", "super_admin"];

export default function ResetInvoiceNumbering() {
  const [loading, setLoading] = useState(true);
  const [shop, setShop] = useState(null);
  const [modalOpen, setModalOpen] = useState(false);
  const [confirmText, setConfirmText] = useState("");
  const [resetting, setResetting] = useState(false);

  const userType = (getUserType() || "").toLowerCase();
  const isAllowed = ALLOWED_TYPES.includes(userType);

  useEffect(() => {
    if (!isAllowed) {
      setLoading(false);
      return;
    }
    loadShop();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const loadShop = async () => {
    try {
      setLoading(true);
      const shopId = getResolvedShopId();
      const rows = await fetchData("shops", null, "id", { id: shopId });
      if (Array.isArray(rows) && rows.length > 0) {
        setShop(rows[0]);
      }
    } catch (error) {
      message.error("Failed to load shop info: " + error.message);
    } finally {
      setLoading(false);
    }
  };

  const handleReset = async () => {
    if (confirmText !== "RESET") return;
    try {
      setResetting(true);
      const response = await axios.post(
        "/reset-invoice-numbering",
        { confirm: "RESET" },
        getHeaders()
      );
      if (response.data?.success) {
        message.success(response.data.message || "Invoice numbering reset successfully");
        setModalOpen(false);
        setConfirmText("");
        loadShop();
      }
    } catch (error) {
      message.error(
        "Failed to reset invoice numbering: " + (error.response?.data?.message || error.message)
      );
    } finally {
      setResetting(false);
    }
  };

  return (
    <Layout>
      <Header title="Reset Invoice Numbering" />

      <Card>
        {!isAllowed ? (
          <Alert
            type="error"
            showIcon
            message="Access restricted"
            description="Only admins can reset invoice numbering for a shop."
          />
        ) : (
          <Spin spinning={loading}>
            <Alert
              type="info"
              showIcon
              message="How this works"
              description={
                "Bills are numbered as a prefix plus a running number (e.g. DEF001, DEF002...). " +
                "There is no separate counter to reset, so resetting assigns your shop a new prefix " +
                "and new bills restart at 001 under it. All your past bills keep their old numbers " +
                "exactly as they are - nothing in your history changes or gets duplicated."
              }
              style={{ marginBottom: 16 }}
            />

            <Text>Current invoice prefix: </Text>
            <Text strong>{shop?.bill_prefix || "-"}</Text>

            <div style={{ marginTop: 16 }}>
              <Button
                danger
                icon={<WarningOutlined />}
                onClick={() => setModalOpen(true)}
                disabled={!shop}
              >
                Reset Invoice Numbering
              </Button>
            </div>
          </Spin>
        )}
      </Card>

      <Modal
        title={
          <span>
            <WarningOutlined style={{ color: "#ff4d4f", marginRight: 8 }} />
            Reset Invoice Numbering
          </span>
        }
        open={modalOpen}
        onCancel={() => {
          setModalOpen(false);
          setConfirmText("");
        }}
        onOk={handleReset}
        okText="Reset Numbering"
        okButtonProps={{ danger: true, disabled: confirmText !== "RESET", loading: resetting }}
        cancelText="Cancel"
      >
        <Alert
          type="warning"
          showIcon
          message={`This will change your shop's invoice prefix from "${shop?.bill_prefix || ""}" to a new one. New bills will start at 001 again under the new prefix.`}
          style={{ marginBottom: 16 }}
        />
        <Text>
          Type <Text strong>RESET</Text> below to confirm:
        </Text>
        <Input
          style={{ marginTop: 8 }}
          placeholder="Type RESET to confirm"
          value={confirmText}
          onChange={(e) => setConfirmText(e.target.value)}
          onPressEnter={handleReset}
        />
      </Modal>
    </Layout>
  );
}
